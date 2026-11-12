; Per-user installer (no admin rights). Built by tools/package.sh, which passes VERSION and EXE.
Unicode true
!include "MUI2.nsh"

!define NAME "Premiere Ecoute Player"
!define ID "premiere-ecoute-player"
!define UNINSTALL_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\${ID}"

Name "${NAME}"
OutFile "${OUT}"
InstallDir "$LOCALAPPDATA\Programs\${ID}"
InstallDirRegKey HKCU "Software\${ID}" "InstallDir"
RequestExecutionLevel user
SetCompressor /SOLID lzma

!define MUI_ICON "..\assets\icon.ico"
!define MUI_UNICON "..\assets\icon.ico"
!define MUI_FINISHPAGE_RUN "$INSTDIR\${ID}.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Launch ${NAME}"

!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"
!insertmacro MUI_LANGUAGE "French"

VIProductVersion "${VERSION}.0"
VIAddVersionKey "ProductName" "${NAME}"
VIAddVersionKey "FileDescription" "${NAME} installer"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "ProductVersion" "${VERSION}"

Section "Install"
  SetOutPath "$INSTDIR"
  ; An update starts this installer while the old player is still quitting: wait (up to 20 s) until
  ; its exe is no longer locked, so it can be replaced, and give up if it never is.
  StrCpy $0 0
  wait_for_exe:
    ClearErrors
    Delete "$INSTDIR\${ID}.exe"
    IfErrors 0 exe_is_free
    IntOp $0 $0 + 1
    IntCmp $0 40 exe_is_locked 0 exe_is_locked
    Sleep 500
    Goto wait_for_exe
  exe_is_locked:
    ; Still running after 20 s: stop here rather than install over a locked exe.
    Abort "${NAME} is still running. Close it and run the installer again."
  exe_is_free:
  File "/oname=${ID}.exe" "${EXE}"
  WriteUninstaller "$INSTDIR\uninstall.exe"
  CreateShortcut "$SMPROGRAMS\${NAME}.lnk" "$INSTDIR\${ID}.exe"
  WriteRegStr HKCU "Software\${ID}" "InstallDir" "$INSTDIR"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayName" "${NAME}"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayIcon" "$INSTDIR\${ID}.exe"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "Publisher" "Premiere Ecoute"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "UninstallString" '"$INSTDIR\uninstall.exe"'
  WriteRegDWORD HKCU "${UNINSTALL_KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINSTALL_KEY}" "NoRepair" 1
SectionEnd

Section "Uninstall"
  Delete "$INSTDIR\${ID}.exe"
  Delete "$INSTDIR\uninstall.exe"
  RMDir "$INSTDIR"
  Delete "$SMPROGRAMS\${NAME}.lnk"
  DeleteRegKey HKCU "${UNINSTALL_KEY}"
  DeleteRegKey HKCU "Software\${ID}"
  ; Settings and sign-in (%APPDATA%\premiere-ecoute-player, Credential Manager) are kept on purpose.
SectionEnd

; A silent run is an update (tools/package.sh output run by the player with /S): start the player
; again, since the finish page that normally offers it is not shown.
Function .onInstSuccess
  IfSilent 0 not_silent
  Sleep 1000
  Exec "$INSTDIR\${ID}.exe"
  not_silent:
FunctionEnd

; A silent update that could not replace the exe leaves the old player in place: start it again if
; it is not running (a second copy of a running player exits at once, so this is harmless).
Function .onInstFailed
  IfSilent 0 not_silent_failed
  Exec "$INSTDIR\${ID}.exe"
  not_silent_failed:
FunctionEnd
