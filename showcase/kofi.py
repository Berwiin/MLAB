"""Ko-fi banner for the README, same design as M-powerplay-FX, text as outlines so it is the same everywhere.
usage: python3 kofi.py folder_with_saira_woff2   needs: fonttools brotli segno; writes docs/img/kofi.svg"""
import sys, os, glob, segno
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
URL = 'https://ko-fi.com/martinfilip'; F = {}
def font(w):
    if w not in F: F[w] = instantiateVariableFont(TTFont(glob.glob(sys.argv[1] + '/saira-latin-wght-normal.woff2')[0]), {'wght': w})
    return F[w]
def text(s, x, y, size, col, w=600, right=False):
    f = font(w); g = f.getGlyphSet(); m = f.getBestCmap(); k = size / f['head'].unitsPerEm; n = [m[ord(c)] for c in s]
    if right: x -= sum(g[q].width for q in n) * k
    p = SVGPathPen(g, ntos=lambda v: '%.1f' % v)
    for q in n: g[q].draw(TransformPen(p, (k, 0, 0, -k, x, y))); x += g[q].width * k
    return '<path fill="%s" d="%s"/>' % (col, p.getCommands())
def cup(x, y, s, col): return '<g transform="translate(%g %g) scale(%g)" fill="none" stroke="%s" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="4" y="9.500" width="12" height="10" rx="3" fill="%s" stroke="none"/><path d="M16 11.500h1.500a2.700 2.700 0 0 1 0 5.400H16"/><path stroke-width="1.600" d="M8 3c-1.200 1.500 1.200 2.300 0 4M12 3c-1.200 1.500 1.200 2.300 0 4"/></g>' % (x, y, s, col, col)
q = [list(r) for r in segno.make(URL, error='l', micro=False).matrix]; N = len(q); P = 4.6; X, Y = 611, 26
o = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 760 167" width="760" height="167" role="img" aria-label="Support this project on Ko-fi, ko-fi.com/martinfilip"><rect width="760" height="167" rx="14" fill="#161b26"/>',
     text('This project runs on coffee', 28, 48, 27, '#ffb21e', 700), text('Free for everyone. If it made your photos more fun, buy me one.', 28, 76, 17, '#c5d2e0', 500),
     '<rect x="22" y="98" width="548" height="46" rx="8" fill="#ffb21e"/>', cup(32, 107, 1.2, '#101318'), text('Support Me', 70, 129, 21, '#101318', 700), text('ko-fi.com/martinfilip', 534, 129, 19, '#101318', 600, True), '<path d="M546 113l8 8-8 8" fill="none" stroke="#101318" stroke-width="3"/>',
     '<rect x="%g" y="%g" width="%g" height="%g" rx="8" fill="#fff"/>' % (X - 12, Y - 12, N * P + 24, N * P + 24), '<path fill="#000" shape-rendering="crispEdges" d="%s"/>' % ''.join('M%.1f %.1fh%.1fv%.1fh-%.1fz' % (X + i * P, Y + j * P, P, P, P) for j in range(N) for i in range(N) if q[j][i]), '</svg>']
open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'docs', 'img', 'kofi.svg'), 'w').write('\n'.join(o)); print(sum(map(len, o)) >> 10, 'KB')
