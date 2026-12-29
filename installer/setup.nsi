Unicode true
!include "MUI2.nsh"
Name "Screen Zoom"
OutFile "ScreenZoom-Setup.exe"
InstallDir "$LOCALAPPDATA\Programs\ScreenZoom"
RequestExecutionLevel user
!define UNKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\ScreenZoom"
!define RUNKEY "Software\Microsoft\Windows\CurrentVersion\Run"
!define MUI_ICON "app\ScreenZoom.ico"
!define MUI_UNICON "app\ScreenZoom.ico"

!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_RUN "$INSTDIR\ScreenZoomApp.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Start Screen Zoom now"
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"

Section
  nsExec::Exec 'taskkill /F /IM ScreenZoom.exe /IM ScreenZoomApp.exe'
  System::Call 'user32::SystemParametersInfoW(i 0x57, i 0, p 0, i 0)'
  Sleep 500
  SetOutPath "$INSTDIR"
  ; files of the older version
  Delete "$INSTDIR\ScreenZoom.exe"
  Delete "$INSTDIR\ScreenZoom.ahk"
  File "app\ScreenZoomApp.exe"
  File "app\ScreenZoom.ico"
  File "app\AutoHotkey-license.txt"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateShortcut "$SMPROGRAMS\Screen Zoom.lnk" "$INSTDIR\ScreenZoomApp.exe" "" "$INSTDIR\ScreenZoom.ico" 0
  CreateShortcut "$DESKTOP\Screen Zoom.lnk" "$INSTDIR\ScreenZoomApp.exe" "" "$INSTDIR\ScreenZoom.ico" 0

  ; Start with Windows is on by default; a reinstall keeps the user's own choice
  ReadRegStr $0 HKCU "${UNKEY}" "DisplayName"
  ReadRegStr $1 HKCU "${RUNKEY}" "ScreenZoom"
  StrCmp $0 "" write
  StrCmp $1 "" done
  write:
  WriteRegStr HKCU "${RUNKEY}" "ScreenZoom" '"$INSTDIR\ScreenZoomApp.exe" /startup'
  done:

  WriteRegStr HKCU "${UNKEY}" "DisplayName" "Screen Zoom"
  WriteRegStr HKCU "${UNKEY}" "DisplayIcon" "$INSTDIR\ScreenZoom.ico"
  WriteRegStr HKCU "${UNKEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  ; tell Explorer to refresh cached icons
  System::Call 'shell32::SHChangeNotify(i 0x08000000, i 0, p 0, p 0)'
SectionEnd

Section "Uninstall"
  nsExec::Exec 'taskkill /F /IM ScreenZoomApp.exe'
  System::Call 'user32::SystemParametersInfoW(i 0x57, i 0, p 0, i 0)'
  Sleep 500
  Delete "$INSTDIR\ScreenZoomApp.exe"
  Delete "$INSTDIR\ScreenZoom.ico"
  Delete "$INSTDIR\AutoHotkey-license.txt"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
  Delete "$SMPROGRAMS\Screen Zoom.lnk"
  Delete "$DESKTOP\Screen Zoom.lnk"
  DeleteRegValue HKCU "${RUNKEY}" "ScreenZoom"
  DeleteRegKey HKCU "${UNKEY}"
  DeleteRegKey HKCU "Software\ScreenZoom"
SectionEnd
