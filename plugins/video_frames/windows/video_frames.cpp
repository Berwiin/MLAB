// Snimky z videa a ukladani MP4 pres Media Foundation (soucast Windows).
// Cista knihovna s funkcemi C, z Dartu se vola pres dart:ffi z vlakna na pozadi.
#include <windows.h>
#include <mfapi.h>
#include <mferror.h>
#include <mfidl.h>
#include <mfreadwrite.h>
#include <propvarutil.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <mutex>
#include <string>
#include <vector>

#define EXPORT extern "C" __declspec(dllexport)

namespace {

template <typename T>
void drop(T*& p) {
  if (p) p->Release();
  p = nullptr;
}

template <typename T>
struct Ref {
  T* p = nullptr;
  Ref() = default;
  Ref(const Ref&) = delete;
  Ref& operator=(const Ref&) = delete;
  ~Ref() { drop(p); }
  T** out() {
    drop(p);
    return &p;
  }
  T* operator->() const { return p; }
  explicit operator bool() const { return p != nullptr; }
};

std::mutex g_lock;
HRESULT g_error = S_OK;

bool start() {
  // kazde volani muze prijit z jineho vlakna
  CoInitializeEx(nullptr, COINIT_MULTITHREADED);
  static const HRESULT hr = MFStartup(MF_VERSION, MFSTARTUP_LITE);
  g_error = hr;
  return SUCCEEDED(hr);
}

bool fail(HRESULT hr) {
  g_error = hr;
  return FAILED(hr);
}

enum class Pixels { nv12, p010, rgb32 };

struct Picture {
  LONGLONG time = -1;
  Ref<IMFSample> sample;
  int bufW = 0, bufH = 0, stride = 0;
  Pixels pixels = Pixels::nv12;
  bool full = false;
  bool bt601 = false;
};

struct Reader {
  std::wstring path;
  Ref<IMFSourceReader> r;
  int w = 0, h = 0;        // zobrazene rozmery ulozeneho obrazu (pred otocenim)
  int cropX = 0, cropY = 0;
  int rot = 0;             // stupne po smeru hodin, o ktere se ma obraz otocit
  double par = 1;
  LONGLONG duration = 0;   // 100 ns
  double fps = 0;
  LONGLONG first = 0;      // cas prvniho snimku
  Pixels pixels = Pixels::nv12;
  int bufW = 0, bufH = 0, stride = 0;
  bool full = false, bt601 = false, hdr = false;
  Picture* cur = nullptr;
  Picture* next = nullptr;
  bool ended = false;

  ~Reader() {
    delete cur;
    delete next;
  }
};

Reader* g_reader = nullptr;

const DWORD kVideo = (DWORD)MF_SOURCE_READER_FIRST_VIDEO_STREAM;

void readType(Reader& v) {
  Ref<IMFMediaType> t;
  if (FAILED(v.r->GetCurrentMediaType(kVideo, t.out()))) return;
  UINT32 a = 0, b = 0;
  if (SUCCEEDED(MFGetAttributeSize(t.p, MF_MT_FRAME_SIZE, &a, &b))) {
    v.bufW = (int)a;
    v.bufH = (int)b;
  }
  UINT32 st = 0;
  if (SUCCEEDED(t->GetUINT32(MF_MT_DEFAULT_STRIDE, &st)) && st != 0) {
    v.stride = (int)(INT32)st;
  } else {
    v.stride = v.pixels == Pixels::nv12 ? v.bufW : (v.pixels == Pixels::p010 ? v.bufW * 2 : v.bufW * 4);
  }
  UINT32 q = 0;
  v.full = SUCCEEDED(t->GetUINT32(MF_MT_VIDEO_NOMINAL_RANGE, &q)) && q == MFNominalRange_0_255;
  q = 0;
  if (SUCCEEDED(t->GetUINT32(MF_MT_YUV_MATRIX, &q)) && q != 0) {
    v.bt601 = q == MFVideoTransferMatrix_BT601;
  } else {
    v.bt601 = false;
  }
}

bool setOutput(Reader& v, const GUID& sub, Pixels px) {
  Ref<IMFMediaType> t;
  if (fail(MFCreateMediaType(t.out()))) return false;
  t->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Video);
  t->SetGUID(MF_MT_SUBTYPE, sub);
  if (fail(v.r->SetCurrentMediaType(kVideo, nullptr, t.p))) return false;
  v.pixels = px;
  return true;
}

bool openReader(Reader& v, bool processing) {
  Ref<IMFAttributes> at;
  if (fail(MFCreateAttributes(at.out(), 2))) return false;
  if (processing) at->SetUINT32(MF_SOURCE_READER_ENABLE_VIDEO_PROCESSING, TRUE);
  if (fail(MFCreateSourceReaderFromURL(v.path.c_str(), at.p, v.r.out()))) return false;
  v.r->SetStreamSelection((DWORD)MF_SOURCE_READER_ALL_STREAMS, FALSE);
  if (fail(v.r->SetStreamSelection(kVideo, TRUE))) return false;
  if (processing) return setOutput(v, MFVideoFormat_RGB32, Pixels::rgb32);
  return setOutput(v, MFVideoFormat_NV12, Pixels::nv12) || setOutput(v, MFVideoFormat_P010, Pixels::p010);
}

void closeReader() {
  delete g_reader;
  g_reader = nullptr;
}

Picture* readNext(Reader& v) {
  while (!v.ended) {
    DWORD flags = 0;
    LONGLONG ts = 0;
    Ref<IMFSample> s;
    if (fail(v.r->ReadSample(kVideo, 0, nullptr, &flags, &ts, s.out()))) {
      v.ended = true;
      return nullptr;
    }
    if (flags & MF_SOURCE_READERF_CURRENTMEDIATYPECHANGED) readType(v);
    if (flags & (MF_SOURCE_READERF_ENDOFSTREAM | MF_SOURCE_READERF_ERROR)) v.ended = true;
    if (!s) continue;
    auto* p = new Picture();
    p->time = ts;
    p->sample.p = s.p;
    s.p = nullptr;
    p->bufW = v.bufW;
    p->bufH = v.bufH;
    p->stride = v.stride;
    p->pixels = v.pixels;
    p->full = v.full;
    p->bt601 = v.bt601;
    return p;
  }
  return nullptr;
}

bool seek(Reader& v, LONGLONG t) {
  delete v.cur;
  delete v.next;
  v.cur = v.next = nullptr;
  v.ended = false;
  PROPVARIANT pv;
  PropVariantInit(&pv);
  pv.vt = VT_I8;
  pv.hVal.QuadPart = std::max<LONGLONG>(0, t);
  const HRESULT hr = v.r->SetCurrentPosition(GUID_NULL, pv);
  return !fail(hr);
}

/// Snimek, ktery je v case t na obrazovce.
Picture* pictureAt(Reader& v, LONGLONG t) {
  if (!v.cur || t < v.cur->time || t > v.cur->time + 15000000LL) {
    if (!seek(v, t)) return nullptr;
  }
  if (v.cur && v.next && t < v.next->time) return v.cur;
  for (;;) {
    if (v.next) {
      if (v.cur && v.next->time > t) return v.cur;
      delete v.cur;
      v.cur = v.next;
      v.next = nullptr;
      if (v.cur->time > t) return v.cur;  // pred prvnim snimkem
    }
    v.next = readNext(v);
    if (!v.next) return v.cur;
  }
}

inline uint8_t clamp8(float x) { return x <= 0 ? 0 : (x >= 255 ? 255 : (uint8_t)(x + 0.5f)); }

// HDR (HLG, PQ) prevedene jednoduse na SDR: linearni svetlo, BT.2020 na BT.709, mekke rameno.
struct Hdr {
  std::vector<float> lin;
  explicit Hdr(bool pq) : lin(1024) {
    for (int i = 0; i < 1024; i++) {
      const double e = i / 1023.0;
      double l;
      if (pq) {
        const double p = std::pow(e, 1 / 78.84375);
        l = std::pow(std::max(p - 0.8359375, 0.0) / (18.8515625 - 18.6875 * p), 1 / 0.1593017578125) * 10000 / 203;
      } else {
        l = e <= 0.5 ? e * e / 3 : (std::exp((e - 0.55991073) / 0.17883277) + 0.28466892) / 12;
        l = std::pow(l, 1.2) * 1000 / 203;
      }
      lin[i] = (float)l;
    }
  }
  static float shape(float x) {
    if (x <= 0) return 0;
    if (x > 0.8f) x = 0.8f + 0.2f * (1 - std::exp(-(x - 0.8f) / 0.6f));
    return x <= 0.0031308f ? 12.92f * x : 1.055f * std::pow(x, 1 / 2.4f) - 0.055f;
  }
  void apply(float& r, float& g, float& b) const {
    auto at = [&](float x) { return lin[(int)std::min(1023.f, std::max(0.f, x * 4.0117647f))]; };
    const float lr = at(r), lg = at(g), lb = at(b);
    r = 255 * shape(1.6605f * lr - 0.5876f * lg - 0.0728f * lb);
    g = 255 * shape(-0.1246f * lr + 1.1329f * lg - 0.0083f * lb);
    b = 255 * shape(-0.0182f * lr - 0.1006f * lg + 1.1187f * lb);
  }
};

Hdr* g_hdr = nullptr;

/// Prevede snimek na RGBA o rozmerech outW x outH vcetne otoceni.
bool convert(Reader& v, Picture& p, int outW, int outH, uint8_t* out) {
  Ref<IMFMediaBuffer> buf;
  if (fail(p.sample->ConvertToContiguousBuffer(buf.out()))) return false;
  BYTE* data = nullptr;
  DWORD len = 0;
  if (fail(buf->Lock(&data, nullptr, &len))) return false;
  const int stride = std::abs(p.stride);
  bool ok = stride > 0;
  int lines = p.bufH;
  if (ok && p.pixels != Pixels::rgb32) {
    // dekoder zarovnava vysku na 16 radku, skutecna je podle velikosti dat
    const int real = (int)((uint64_t)len * 2 / 3 / stride);
    if (real > lines) lines = real;
    ok = (uint64_t)stride * lines * 3 / 2 <= len;
  } else if (ok) {
    ok = (uint64_t)stride * lines <= len;
  }
  if (ok) {
    const bool swap = v.rot == 90 || v.rot == 270;
    // prumer bodu pri zmenseni, nejvys 8 x 8 vzorku na bod
    const double sx = (swap ? v.h : v.w) / (double)outW, sy = (swap ? v.w : v.h) / (double)outH;
    const int nx = std::min(8, std::max(1, (int)std::ceil(sx))), ny = std::min(8, std::max(1, (int)std::ceil(sy)));
    const float yo = p.full ? 0.f : 16.f, ys = p.full ? 1.f : 255.f / 219.f, cs = p.full ? 1.f : 255.f / 224.f;
    float rv = 1.5748f, gu = -0.1873f, gv = -0.4681f, bu = 1.8556f;
    if (p.bt601) rv = 1.402f, gu = -0.344136f, gv = -0.714136f, bu = 1.772f;
    if (v.hdr) rv = 1.4746f, gu = -0.16455f, gv = -0.57135f, bu = 1.8814f;
    const float inv = 1.f / (nx * ny);
    for (int y = 0; y < outH; y++) {
      for (int x = 0; x < outW; x++) {
        float a = 0, b = 0, c = 0;
        for (int j = 0; j < ny; j++) {
          for (int i = 0; i < nx; i++) {
            const int dx = std::min((swap ? v.h : v.w) - 1, (int)((x + (i + 0.5) / nx) * sx));
            const int dy = std::min((swap ? v.w : v.h) - 1, (int)((y + (j + 0.5) / ny) * sy));
            int px, py;
            switch (v.rot) {
              case 90: px = dy; py = v.h - 1 - dx; break;
              case 180: px = v.w - 1 - dx; py = v.h - 1 - dy; break;
              case 270: px = v.w - 1 - dy; py = dx; break;
              default: px = dx; py = dy;
            }
            px = std::min(p.bufW - 1, px + v.cropX);
            py = std::min(lines - 1, py + v.cropY);
            if (p.pixels == Pixels::nv12) {
              a += data[(size_t)py * stride + px];
              const uint8_t* q = data + (size_t)stride * (lines + py / 2) + (px & ~1);
              b += q[0];
              c += q[1];
            } else if (p.pixels == Pixels::p010) {
              a += *(const uint16_t*)(data + (size_t)py * stride + px * 2) / 256.f;
              const uint16_t* q = (const uint16_t*)(data + (size_t)stride * (lines + py / 2) + (px & ~1) * 2);
              b += q[0] / 256.f;
              c += q[1] / 256.f;
            } else {
              const int row = p.stride < 0 ? lines - 1 - py : py;
              const uint8_t* q = data + (size_t)row * stride + px * 4;
              a += q[2];
              b += q[1];
              c += q[0];
            }
          }
        }
        a *= inv;
        b *= inv;
        c *= inv;
        uint8_t* o = out + ((size_t)y * outW + x) * 4;
        float r = a, g = b, bl = c;
        if (p.pixels != Pixels::rgb32) {
          const float yy = (a - yo) * ys, u = (b - 128) * cs, w = (c - 128) * cs;
          r = yy + rv * w;
          g = yy + gu * u + gv * w;
          bl = yy + bu * u;
          if (v.hdr && g_hdr) g_hdr->apply(r, g, bl);
        }
        o[0] = clamp8(r);
        o[1] = clamp8(g);
        o[2] = clamp8(bl);
        o[3] = 255;
      }
    }
  } else {
    g_error = MF_E_BUFFERTOOSMALL;
  }
  buf->Unlock();
  return ok;
}

bool openVideo(const wchar_t* path) {
  if (g_reader && g_reader->path == path) return true;
  closeReader();
  auto* v = new Reader();
  v->path = path;
  if (!openReader(*v, false) && !openReader(*v, true)) {
    delete v;
    return false;
  }
  Ref<IMFMediaType> n;
  UINT32 a = 0, b = 0;
  if (fail(v->r->GetNativeMediaType(kVideo, 0, n.out())) || fail(MFGetAttributeSize(n.p, MF_MT_FRAME_SIZE, &a, &b)) || !a || !b) {
    delete v;
    return false;
  }
  v->w = (int)a;
  v->h = (int)b;
  MFVideoArea area{};
  if (SUCCEEDED(n->GetBlob(MF_MT_MINIMUM_DISPLAY_APERTURE, (UINT8*)&area, sizeof(area), nullptr)) && area.Area.cx > 0 && area.Area.cy > 0) {
    v->cropX = area.OffsetX.value;
    v->cropY = area.OffsetY.value;
    v->w = area.Area.cx;
    v->h = area.Area.cy;
  }
  UINT32 num = 1, den = 1;
  if (SUCCEEDED(MFGetAttributeRatio(n.p, MF_MT_PIXEL_ASPECT_RATIO, &num, &den)) && num && den) v->par = num / (double)den;
  UINT32 fn = 0, fd = 0;
  if (SUCCEEDED(MFGetAttributeRatio(n.p, MF_MT_FRAME_RATE, &fn, &fd)) && fd) v->fps = fn / (double)fd;
  UINT32 q = 0;
  if (SUCCEEDED(n->GetUINT32(MF_MT_VIDEO_ROTATION, &q))) v->rot = (int)(q % 360);
  q = 0;
  if (SUCCEEDED(n->GetUINT32(MF_MT_TRANSFER_FUNCTION, &q)) && (q == 15 || q == 16)) {  // 2084 (PQ), HLG
    v->hdr = v->pixels != Pixels::rgb32;
    delete g_hdr;
    g_hdr = new Hdr(q == 15);
  }
  PROPVARIANT pv;
  PropVariantInit(&pv);
  if (SUCCEEDED(v->r->GetPresentationAttribute((DWORD)MF_SOURCE_READER_MEDIASOURCE, MF_PD_DURATION, &pv)) && pv.vt == VT_UI8) {
    v->duration = (LONGLONG)pv.uhVal.QuadPart;
  }
  PropVariantClear(&pv);
  readType(*v);
  // prvni snimek ukaze posun casu (B snimky) a jestli jde video vubec dekodovat
  v->cur = readNext(*v);
  if (!v->cur) {
    delete v;
    if (SUCCEEDED(g_error)) g_error = MF_E_TOPO_CODEC_NOT_FOUND;
    return false;
  }
  v->first = v->cur->time;
  g_reader = v;
  return true;
}

void displaySize(const Reader& v, int& w, int& h) {
  const int pw = (int)std::lround(v.w * v.par);
  const bool swap = v.rot == 90 || v.rot == 270;
  w = swap ? v.h : pw;
  h = swap ? pw : v.h;
}

// ---------- ukladani MP4 ----------

struct Writer {
  Ref<IMFSinkWriter> w;
  DWORD stream = 0;
  int width = 0, height = 0, fps = 30;
  LONGLONG index = 0;
};

Writer* g_writer = nullptr;

}  // namespace

EXPORT int32_t vf_error() { return (int32_t)g_error; }

/// info: sirka, vyska, delka v ms, tisiciny snimku za sekundu. Vraci 1 pri uspechu.
EXPORT int32_t vf_open(const wchar_t* path, int32_t* info) {
  std::lock_guard<std::mutex> l(g_lock);
  if (!start() || !openVideo(path)) return 0;
  int w = 0, h = 0;
  displaySize(*g_reader, w, h);
  info[0] = w;
  info[1] = h;
  info[2] = (int32_t)(g_reader->duration / 10000);
  info[3] = (int32_t)std::lround(g_reader->fps * 1000);
  return 1;
}

/// RGBA snimek v case ms, siroky nejvys maxW. Pamet uvolni vf_free.
EXPORT uint8_t* vf_frame(const wchar_t* path, int64_t ms, int32_t maxW, int32_t* info) {
  std::lock_guard<std::mutex> l(g_lock);
  if (!start() || !openVideo(path)) return nullptr;
  int w = 0, h = 0;
  displaySize(*g_reader, w, h);
  const double k = std::min(1.0, maxW / (double)w);
  const int ow = std::max(2, (int)std::lround(w * k)), oh = std::max(2, (int)std::lround(h * k));
  Picture* p = pictureAt(*g_reader, ms * 10000 + g_reader->first);
  if (!p) return nullptr;
  auto* out = (uint8_t*)std::malloc((size_t)ow * oh * 4);
  if (!out) return nullptr;
  if (!convert(*g_reader, *p, ow, oh, out)) {
    std::free(out);
    return nullptr;
  }
  info[0] = ow;
  info[1] = oh;
  return out;
}

EXPORT void vf_free(uint8_t* p) { std::free(p); }

EXPORT void vf_close() {
  std::lock_guard<std::mutex> l(g_lock);
  closeReader();
}

EXPORT int32_t vf_enc_start(const wchar_t* path, int32_t width, int32_t height, int32_t fps, int32_t bitrate) {
  std::lock_guard<std::mutex> l(g_lock);
  if (!start()) return 0;
  delete g_writer;
  g_writer = nullptr;
  auto* w = new Writer();
  w->width = width;
  w->height = height;
  w->fps = std::max(1, fps);
  Ref<IMFMediaType> out, in;
  auto common = [&](IMFMediaType* t) {
    t->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Video);
    t->SetUINT32(MF_MT_INTERLACE_MODE, MFVideoInterlace_Progressive);
    MFSetAttributeSize(t, MF_MT_FRAME_SIZE, (UINT32)width, (UINT32)height);
    MFSetAttributeRatio(t, MF_MT_FRAME_RATE, (UINT32)w->fps, 1);
    MFSetAttributeRatio(t, MF_MT_PIXEL_ASPECT_RATIO, 1, 1);
    t->SetUINT32(MF_MT_YUV_MATRIX, MFVideoTransferMatrix_BT709);
    t->SetUINT32(MF_MT_VIDEO_PRIMARIES, MFVideoPrimaries_BT709);
    t->SetUINT32(MF_MT_TRANSFER_FUNCTION, MFVideoTransFunc_709);
    t->SetUINT32(MF_MT_VIDEO_NOMINAL_RANGE, MFNominalRange_16_235);
  };
  bool ok = !fail(MFCreateSinkWriterFromURL(path, nullptr, nullptr, w->w.out())) &&
            !fail(MFCreateMediaType(out.out())) && !fail(MFCreateMediaType(in.out()));
  if (ok) {
    common(out.p);
    out->SetGUID(MF_MT_SUBTYPE, MFVideoFormat_H264);
    out->SetUINT32(MF_MT_AVG_BITRATE, (UINT32)bitrate);
    out->SetUINT32(MF_MT_MPEG2_PROFILE, 100);  // High
    common(in.p);
    in->SetGUID(MF_MT_SUBTYPE, MFVideoFormat_NV12);
    in->SetUINT32(MF_MT_DEFAULT_STRIDE, (UINT32)width);
    ok = !fail(w->w->AddStream(out.p, &w->stream)) && !fail(w->w->SetInputMediaType(w->stream, in.p, nullptr)) &&
         !fail(w->w->BeginWriting());
  }
  if (!ok) {
    delete w;
    return 0;
  }
  g_writer = w;
  return 1;
}

EXPORT int32_t vf_enc_frame(const uint8_t* rgba) {
  std::lock_guard<std::mutex> l(g_lock);
  Writer* w = g_writer;
  if (!w || !start()) return 0;
  const int W = w->width, H = w->height;
  const DWORD size = (DWORD)(W * H * 3 / 2);
  Ref<IMFMediaBuffer> buf;
  BYTE* d = nullptr;
  if (fail(MFCreateMemoryBuffer(size, buf.out())) || fail(buf->Lock(&d, nullptr, nullptr))) return 0;
  for (int y = 0; y < H; y++) {
    const uint8_t* s = rgba + (size_t)y * W * 4;
    for (int x = 0; x < W; x++, s += 4) {
      d[y * W + x] = clamp8(16 + 0.182586f * s[0] + 0.614231f * s[1] + 0.062007f * s[2]);
    }
  }
  BYTE* uv = d + (size_t)W * H;
  for (int y = 0; y + 1 < H; y += 2) {
    for (int x = 0; x + 1 < W; x += 2) {
      const uint8_t* a = rgba + ((size_t)y * W + x) * 4;
      const uint8_t* b = a + (size_t)W * 4;
      const float r = (a[0] + a[4] + b[0] + b[4]) * 0.25f, g = (a[1] + a[5] + b[1] + b[5]) * 0.25f,
                  l = (a[2] + a[6] + b[2] + b[6]) * 0.25f;
      BYTE* o = uv + (size_t)(y / 2) * W + x;
      o[0] = clamp8(128 - 0.100644f * r - 0.338572f * g + 0.439216f * l);
      o[1] = clamp8(128 + 0.439216f * r - 0.398942f * g - 0.040274f * l);
    }
  }
  buf->Unlock();
  buf->SetCurrentLength(size);
  Ref<IMFSample> smp;
  if (fail(MFCreateSample(smp.out()))) return 0;
  smp->AddBuffer(buf.p);
  const LONGLONG t0 = w->index * 10000000LL / w->fps, t1 = (w->index + 1) * 10000000LL / w->fps;
  smp->SetSampleTime(t0);
  smp->SetSampleDuration(t1 - t0);
  w->index++;
  return fail(w->w->WriteSample(w->stream, smp.p)) ? 0 : 1;
}

EXPORT int32_t vf_enc_finish() {
  std::lock_guard<std::mutex> l(g_lock);
  if (!g_writer || !start()) return 0;
  const HRESULT hr = g_writer->w->Finalize();
  delete g_writer;
  g_writer = nullptr;
  return fail(hr) ? 0 : 1;
}
