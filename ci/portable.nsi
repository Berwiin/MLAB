; MLAB.exe jako jeden soubor. Po spusteni se rozbali do docasne slozky, spusti MLAB
; a po zavreni docasnou slozku zase smaze. Nic neinstaluje a nepotrebuje spravce.
Unicode true
Name "MLAB"
OutFile "${OUT}"
Icon "${ICON}"
RequestExecutionLevel user
SilentInstall silent
SetCompressor /SOLID lzma
VIProductVersion "${VERSION}.0"
VIAddVersionKey "ProductName" "MLAB"
VIAddVersionKey "FileDescription" "MLAB"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "ProductVersion" "${VERSION}"
VIAddVersionKey "LegalCopyright" "Martin Filip"

Section
  InitPluginsDir
  SetOutPath "$PLUGINSDIR\MLAB"
  File /r "${DIR}\*.*"
  ExecWait '"$PLUGINSDIR\MLAB\MLAB.exe"' $0
  SetOutPath "$TEMP"
  SetErrorLevel $0
SectionEnd
