#Requires AutoHotkey v2.0 64-bit
#SingleInstance Force

; Screen Zoom - live zoom for Windows, separate for every monitor.
; On the main monitor each frame is drawn off screen and copied in a single step, so it cannot shake.
; Other (virtual) screens use the Windows Magnification API.
;
;@Ahk2Exe-SetName Screen Zoom
;@Ahk2Exe-SetDescription Screen Zoom
;@Ahk2Exe-SetVersion 1.0.0

START := 2.0      ; zoom level when switched on
STEP := 1.25      ; each scroll notch multiplies the zoom by this
MAXZOOM := 16.0
SMOOTH := 0.25    ; 0.05 = very soft, 1.0 = instant

; Monitor number of the virtual screen. 0 = every monitor except the main one.
; Zoom on a virtual screen uses the Magnification API, because that is visible to screen capture.
VIRTUAL := 0

DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")   ; real pixels on every monitor
CoordMode "Mouse", "Screen"
DllCall("winmm\timeBeginPeriod", "uint", 1)                 ; precise timer for smooth animation

DllCall("LoadLibrary", "str", "magnification.dll", "ptr")
DllCall("magnification\MagInitialize")

zooms := Map()    ; monitor number -> MonitorZoom

; Stop Windows from painting a blank background over our pictures
OnMessage(0x14, KeepPicture)

KeepPicture(wParam, lParam, msg, hwnd)
{
    for index, z in zooms
        if (hwnd = z.host.Hwnd)
            return 1
}

MonitorUnderMouse()
{
    MouseGetPos &x, &y
    Loop MonitorGetCount()
    {
        MonitorGet A_Index, &l, &t, &r, &b
        if (x >= l && x < r && y >= t && y < b)
            return A_Index
    }
    return MonitorGetPrimary()
}

; The zoom on the monitor under the mouse, or 0 when that monitor is not zoomed
Current()
{
    index := MonitorUnderMouse()
    return zooms.Has(index) ? zooms[index] : 0
}

CanZoom()
{
    z := Current()
    return z && !z.locked
}

IsVirtual(index)
{
    return VIRTUAL ? index = VIRTUAL : index != MonitorGetPrimary()
}

class MonitorZoom
{
    __New(index)
    {
        MonitorGet index, &l, &t, &r, &b
        this.l := l, this.t := t, this.w := r - l, this.h := b - t
        this.level := 1.0      ; zoom shown now
        this.target := START   ; zoom we are moving towards
        this.locked := false
        this.lastTop := 0
        this.virtual := IsVirtual(index)
        MouseGetPos &x, &y
        this.x := x, this.y := y

        ; Click-through, always on top window that covers this monitor
        this.host := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale +E0x80000 +E0x20")
        this.CreateMarks()
        if this.virtual
        {
            this.CreateMagnifier()
            return
        }
        ; Leave our own window out of screen capture, otherwise we would zoom our own picture
        if !DllCall("SetWindowDisplayAffinity", "ptr", this.host.Hwnd, "uint", 0x11)
        {
            MsgBox "This Windows version cannot hide the zoom window from capture. Error: " A_LastError
            ExitApp
        }
        this.SetAlpha(0)   ; stay invisible until the first frame is ready
        this.host.Show("NoActivate x" l " y" t " w" this.w " h" this.h)

        this.screenDC := DllCall("GetDC", "ptr", 0, "ptr")
        this.winDC := DllCall("GetDC", "ptr", this.host.Hwnd, "ptr")
        this.memDC := DllCall("CreateCompatibleDC", "ptr", this.screenDC, "ptr")
        this.bitmap := DllCall("CreateCompatibleBitmap", "ptr", this.screenDC, "int", this.w, "int", this.h, "ptr")
        this.oldBitmap := DllCall("SelectObject", "ptr", this.memDC, "ptr", this.bitmap, "ptr")
        DllCall("SetStretchBltMode", "ptr", this.memDC, "int", 3)

        this.Draw()
        this.SetAlpha(255)
    }

    ; For virtual screens: a Windows magnifier control, which also shows up in screen capture
    CreateMagnifier()
    {
        this.SetAlpha(255)
        this.host.Show("NoActivate x" this.l " y" this.t " w" this.w " h" this.h)
        this.mag := DllCall("CreateWindowExW", "uint", 0, "str", "Magnifier", "str", "", "uint", 0x50000000
            , "int", 0, "int", 0, "int", this.w, "int", this.h
            , "ptr", this.host.Hwnd, "ptr", 0, "ptr", DllCall("GetModuleHandleW", "ptr", 0, "ptr"), "ptr", 0, "ptr")
        list := Buffer(2 * A_PtrSize)   ; do not magnify our own windows
        NumPut("ptr", this.host.Hwnd, "ptr", this.notice.Hwnd, list)
        DllCall("magnification\MagSetWindowFilterList", "ptr", this.mag, "uint", 0, "int", 2, "ptr", list)
        this.shown := 0             ; zoom level the control currently uses
        this.Draw()
    }

    DrawMagnifier()
    {
        level := this.level
        rect := Buffer(16)
        left := Round(this.x - (this.x - this.l) / level)
        top := Round(this.y - (this.y - this.t) / level)
        NumPut("int", left, "int", top, "int", left + Round(this.w / level), "int", top + Round(this.h / level), rect)
        DllCall("magnification\MagSetWindowSource", "ptr", this.mag, "ptr", rect)
        if (this.shown != level)
        {
            matrix := Buffer(36, 0)
            NumPut("float", level, matrix, 0)
            NumPut("float", level, matrix, 16)
            NumPut("float", 1.0, matrix, 32)
            DllCall("magnification\MagSetWindowTransform", "ptr", this.mag, "ptr", matrix)
            this.shown := level
        }
        DllCall("RedrawWindow", "ptr", this.mag, "ptr", 0, "ptr", 0, "uint", 0x101)
    }

    ; The "locked / unlocked" box
    CreateMarks()
    {
        options := "+AlwaysOnTop -Caption +ToolWindow -DPIScale +E0x80000 +E0x20 +Owner" this.host.Hwnd
        this.boxW := Round(200 * A_ScreenDPI / 96), this.boxH := Round(36 * A_ScreenDPI / 96)

        this.notice := Gui(options)
        this.notice.MarginX := 0, this.notice.MarginY := 0
        this.notice.SetFont("s12 bold cWhite", "Segoe UI")
        this.noticeText := this.notice.AddText("x0 y0 w" this.boxW " h" this.boxH " Center +0x200", "")
        this.noticeUntil := 0

        DllCall("SetLayeredWindowAttributes", "ptr", this.notice.Hwnd, "uint", 0, "uchar", 240, "uint", 2)
        ; on a virtual screen this must stay visible to capture, the magnifier skips it by itself
        if !this.virtual
            DllCall("SetWindowDisplayAffinity", "ptr", this.notice.Hwnd, "uint", 0x11)
    }

    ; Show a window at x, y above everything else without taking the focus
    Place(hwnd, x, y, w, h)
    {
        if DllCall("IsWindowVisible", "ptr", hwnd)
            DllCall("SetWindowPos", "ptr", hwnd, "ptr", 0, "int", x, "int", y, "int", w, "int", h, "uint", 0x214)
        else
            DllCall("SetWindowPos", "ptr", hwnd, "ptr", -1, "int", x, "int", y, "int", w, "int", h, "uint", 0x50)
    }

    DrawMarks()
    {
        if (A_TickCount < this.noticeUntil)
            this.Place(this.notice.Hwnd, this.noticeX, this.noticeY, this.boxW, this.boxH)
        else
            DllCall("ShowWindow", "ptr", this.notice.Hwnd, "int", 0)
    }

    SetAlpha(value)
    {
        DllCall("SetLayeredWindowAttributes", "ptr", this.host.Hwnd, "uint", 0, "uchar", value, "uint", 2)
    }

    Close()
    {
        this.notice.Destroy()
        if this.virtual
        {
            this.host.Destroy()
            return
        }
        DllCall("SelectObject", "ptr", this.memDC, "ptr", this.oldBitmap)
        DllCall("DeleteObject", "ptr", this.bitmap)
        DllCall("DeleteDC", "ptr", this.memDC)
        DllCall("ReleaseDC", "ptr", this.host.Hwnd, "ptr", this.winDC)
        DllCall("ReleaseDC", "ptr", 0, "ptr", this.screenDC)
        this.host.Destroy()
    }

    ToggleLock()
    {
        this.locked := !this.locked
        this.target := this.level   ; stop any glide that is still running
        ; Red box when locked, green box when unlocked
        this.notice.BackColor := this.locked ? "C62828" : "2E7D32"
        this.noticeText.Value := Chr(this.locked ? 0x1F512 : 0x1F513) "  Zoom " (this.locked ? "locked" : "unlocked")
        this.noticeText.Redraw()
        MouseGetPos &mx, &my
        this.noticeX := Max(this.l, Min(mx + 24, this.l + this.w - this.boxW))
        this.noticeY := Max(this.t, Min(my + 56, this.t + this.h - this.boxH))
        this.noticeUntil := A_TickCount + 1500
    }

    Draw()
    {
        ; Virtual screens jump straight to the new zoom (gliding would make that method shake)
        if this.virtual
            this.level := this.target

        ; Glide towards the target zoom
        if (this.level != this.target)
        {
            this.level += (this.target - this.level) * Min(SMOOTH, 1.0)
            if (Abs(this.target - this.level) < 0.005)
                this.level := this.target
        }
        level := this.level

        ; Follow the mouse only while it is on this monitor and not locked
        MouseGetPos &mx, &my
        if (!this.locked && mx >= this.l && mx < this.l + this.w && my >= this.t && my < this.t + this.h)
            this.x := mx, this.y := my

        ; Stay above the taskbar and other topmost windows
        if (A_TickCount - this.lastTop > 30)
        {
            this.lastTop := A_TickCount
            DllCall("SetWindowPos", "ptr", this.host.Hwnd, "ptr", -1, "int", 0, "int", 0, "int", 0, "int", 0, "uint", 0x13)
        }

        if this.virtual
        {
            this.DrawMagnifier()
            this.DrawMarks()
            return
        }

        ; The point under the cursor stays in place, so clicks land correctly
        exactX := this.x - (this.x - this.l) / level
        exactY := this.y - (this.y - this.t) / level
        left := Floor(exactX), top := Floor(exactY)
        srcW := Ceil(this.w / level) + 1, srcH := Ceil(this.h / level) + 1
        ; Draw the leftover fraction of a pixel as an offset, so the picture does not jump
        destX := -Round((exactX - left) * level), destY := -Round((exactY - top) * level)

        DllCall("StretchBlt", "ptr", this.memDC, "int", destX, "int", destY, "int", Round(srcW * level), "int", Round(srcH * level)
            , "ptr", this.screenDC, "int", left, "int", top, "int", srcW, "int", srcH, "uint", 0x00CC0020)
        DllCall("BitBlt", "ptr", this.winDC, "int", 0, "int", 0, "int", this.w, "int", this.h
            , "ptr", this.memDC, "int", 0, "int", 0, "uint", 0x00CC0020)
        this.DrawMarks()
    }
}

Refresh()
{
    Critical    ; no hotkey may run in the middle of one frame
    if !zooms.Count
        return
    DllCall("dwmapi\DwmFlush")   ; one frame per screen refresh
    for index, z in zooms
        z.Draw()
    UpdateCursor()
}

; Zoom on / off for the monitor under the mouse (also when locked); other monitors are not touched
ToggleZoom()
{
    Critical
    index := MonitorUnderMouse()
    if zooms.Has(index)
    {
        zooms[index].Close()
        zooms.Delete(index)
    }
    else
        zooms[index] := MonitorZoom(index)
    SetTimer Refresh, zooms.Count ? 15 : 0
    UpdateCursor()
}

; Zooming all the way out stays at 100%; only the on / off button turns zoom off
ChangeZoom(factor)
{
    if z := Current()
        z.target := Max(1.0, Min(z.target * factor, MAXZOOM))
}

ToggleCurrentLock()
{
    if z := Current()
        z.ToggleLock()
}


; ---------------------------------------------------------------------------
; While zoomed the mouse pointer itself becomes a lens: the centre dot clicks.
; It is the real pointer, so it cannot lag behind.
; ---------------------------------------------------------------------------
ICONKEY := "HKCU\Software\ScreenZoom"
CURSORIDS := [32512, 32513, 32649, 32515]   ; arrow, text, hand, cross
cursorSet := Map()      ; "zoom" / "lock" -> cursor
cursorShown := ""
iconsOn := true
SIZES := [{text: "Small", factor: 0.6}, {text: "Medium", factor: 0.75}, {text: "Large", factor: 1.0}]
sizeIndex := 1

RestoreCursors(*)
{
    DllCall("SystemParametersInfoW", "uint", 0x57, "uint", 0, "ptr", 0, "uint", 0)
}

; Distance from a point to the line between two points
LineDistance(x, y, ax, ay, bx, by)
{
    t := ((x - ax) * (bx - ax) + (y - ay) * (by - ay)) / ((bx - ax) ** 2 + (by - ay) ** 2)
    t := Max(0, Min(1, t))
    return Sqrt((x - ax - t * (bx - ax)) ** 2 + (y - ay - t * (by - ay)) ** 2)
}

; Colour of one point of the design, drawn on a 34 x 34 grid. 0 means transparent
LensPoint(x, y, locked)
{
    main := locked ? 0xD32F2F : 0x1668DC
    white := 0xFFFFFF
    d := Sqrt((x - 13) ** 2 + (y - 13) ** 2)    ; distance from the centre of the lens

    if locked
    {
        ; padlock in its own round badge
        if (x >= 19.36 && x <= 27.64 && y >= 21.88 && y <= 28)
            return white
        arc := Sqrt((x - 23.5) ** 2 + (y - 20.26) ** 2)
        if (y <= 20.26 && Abs(arc - 2.52) <= 0.81) || (y > 20.26 && y < 21.9 && Abs(Abs(x - 23.5) - 2.52) <= 0.81)
            return white
        b := Sqrt((x - 23.5) ** 2 + (y - 23.5) ** 2)
        if (b <= 7.2)
            return main
        if (b <= 8.8)
            return white
    }
    if (d <= 2.3)
        return main
    if (d <= 3.7)
        return white
    if (Abs(d - 10) <= 1.7)
        return main
    if (Abs(d - 10) <= 3)
        return white
    if !locked
    {
        h := LineDistance(x, y, 20, 20, 29, 29)
        if (h <= 2.3)
            return main
        if (h <= 4)
            return white
    }
    return 0
}

; Returns 0 if the pointer cannot be made
MakeCursor(locked)
{
    ; same size as the normal arrow, so Windows does not have to stretch it
    info := Buffer(A_PtrSize = 8 ? 32 : 20, 0)
    if !DllCall("GetIconInfo", "ptr", DllCall("LoadCursorW", "ptr", 0, "ptr", 32512, "ptr"), "ptr", info)
        return 0
    hMask := NumGet(info, A_PtrSize = 8 ? 16 : 12, "ptr")
    hColor := NumGet(info, A_PtrSize = 8 ? 24 : 16, "ptr")
    bmp := Buffer(A_PtrSize = 8 ? 32 : 24, 0)
    DllCall("GetObjectW", "ptr", hColor ? hColor : hMask, "int", bmp.Size, "ptr", bmp)
    size := Max(NumGet(bmp, 4, "int"), 32)
    DllCall("DeleteObject", "ptr", hMask)
    if hColor
        DllCall("DeleteObject", "ptr", hColor)

    head := Buffer(40, 0)
    NumPut("uint", 40, "int", size, "int", -size, "ushort", 1, "ushort", 32, head)
    bits := 0
    image := DllCall("CreateDIBSection", "ptr", 0, "ptr", head, "uint", 0, "ptr*", &bits, "ptr", 0, "uint", 0, "ptr")

    ; the picture stays the size of the arrow, only the drawing inside it gets smaller
    drawn := size * SIZES[sizeIndex].factor
    hot := Round(14 * drawn / 34 - 0.5)         ; pixel under the centre dot
    unit := 34 / drawn
    Loop size
    {
        py := A_Index - 1
        Loop size
        {
            px := A_Index - 1
            ; 16 samples per pixel give smooth edges
            r := 0, g := 0, b := 0, n := 0
            Loop 4
            {
                y := 13 + (py - hot + (A_Index - 2.5) / 4) * unit
                Loop 4
                {
                    x := 13 + (px - hot + (A_Index - 2.5) / 4) * unit
                    if c := LensPoint(x, y, locked)
                        r += c >> 16, g += (c >> 8) & 255, b += c & 255, n++
                }
            }
            if n
                NumPut("uint", (Round(n * 255 / 16) << 24) | (Round(r / n) << 16) | (Round(g / n) << 8) | Round(b / n), bits, (py * size + px) * 4)
        }
    }

    empty := Buffer(((size + 15) // 16) * 2 * size, 0)
    mask := DllCall("CreateBitmap", "int", size, "int", size, "uint", 1, "uint", 1, "ptr", empty, "ptr")
    NumPut("uint", 0, info, 0), NumPut("uint", hot, info, 4), NumPut("uint", hot, info, 8)
    NumPut("ptr", mask, info, A_PtrSize = 8 ? 16 : 12)
    NumPut("ptr", image, info, A_PtrSize = 8 ? 24 : 16)
    cursor := DllCall("CreateIconIndirect", "ptr", info, "ptr")
    DllCall("DeleteObject", "ptr", mask)
    DllCall("DeleteObject", "ptr", image)
    return cursor
}

InitCursors()
{
    global iconsOn, sizeIndex
    RestoreCursors()        ; also cleans up if the app was ended by force last time
    iconsOn := RegRead(ICONKEY, "CursorIcon", 1) != 0
    sizeIndex := Max(1, Min(RegRead(ICONKEY, "CursorSize", 1), SIZES.Length))
    BuildCursors()
    OnExit(ExitCursors)
}

BuildCursors()
{
    global cursorShown
    for kind, cursor in cursorSet
        if cursor
            DllCall("DestroyCursor", "ptr", cursor)
    cursorSet["zoom"] := MakeCursor(false)
    cursorSet["lock"] := MakeCursor(true)
    cursorShown := "?"      ; show it again on the next update
}

ExitCursors(*)
{
    RestoreCursors()
}

; Show the pointer that fits the monitor the mouse is on
UpdateCursor()
{
    global cursorShown
    z := Current()
    want := (iconsOn && z) ? (z.locked ? "lock" : "zoom") : ""
    if (want = cursorShown)
        return
    cursorShown := want
    if (want = "" || !cursorSet.Has(want) || !cursorSet[want])
    {
        RestoreCursors()
        return
    }
    for id in CURSORIDS
        ; SetSystemCursor takes ownership, so it gets a copy
        DllCall("SetSystemCursor", "ptr", DllCall("CopyImage", "ptr", cursorSet[want], "uint", 2, "int", 0, "int", 0, "uint", 0, "ptr"), "uint", id)
}

; ---------------------------------------------------------------------------
; Buttons chosen by the user
; ---------------------------------------------------------------------------
SETKEY := "HKCU\Software\ScreenZoom"
ACTIONS := [
    {id: "Toggle", text: "Zoom on / off",  def: "MButton"},
    {id: "In",     text: "Zoom in",        def: "WheelUp"},
    {id: "Out",    text: "Zoom out",       def: "WheelDown"},
    {id: "Lock",   text: "Lock / unlock",  def: "LButton+RButton"}]
binds := Map()      ; action id -> "Key+Key"
active := []        ; hotkeys switched on right now
capturing := false
wheelSeen := ""

LoadBinds()
{
    for a in ACTIONS
        binds[a.id] := RegRead(SETKEY, a.id, a.def)
}

IsMouseKey(k)
{
    return k ~= "^(LButton|RButton|MButton|XButton1|XButton2)$"
}

Allowed(id)
{
    if capturing
        return false
    if (id = "Toggle")
        return true
    if (id = "Lock")
        return Current() != 0
    return CanZoom()
}

AllHeld(keys)
{
    for k in keys
        if !GetKeyState(k, "P")
            return false
    return true
}

; One hotkey: "trigger" pressed while every key in "held" is down
AddHotkey(id, trigger, held)
{
    condition := (*) => AllHeld(held) && Allowed(id)
    action := (*) => RunAction(id)
    name := trigger
    for k in held
        if (k ~= "^(Ctrl|Alt|Shift|LWin)$")
            name := "*" trigger
    HotIf condition
    Hotkey name, action, "On"
    HotIf
    active.Push({condition: condition, name: name})
}

RunAction(id)
{
    if (id = "Toggle")
        ToggleZoom()
    else if (id = "In")
        ChangeZoom(STEP)
    else if (id = "Out")
        ChangeZoom(1 / STEP)
    else
        ToggleCurrentLock()
}

ApplyBinds()
{
    global active
    for h in active
    {
        HotIf h.condition
        Hotkey h.name, "Off"
    }
    HotIf
    active := []
    ; longer combinations first, so they win over single buttons
    Loop 4
    {
        size := 5 - A_Index
        for a in ACTIONS
        {
            keys := StrSplit(binds[a.id], "+")
            if (Min(keys.Length, 4) != size)
                continue
            onlyMouse := true
            for k in keys
                if !IsMouseKey(k)
                    onlyMouse := false
            ; mouse button pairs work in either order, otherwise the last key is the trigger
            for i, trigger in keys
            {
                if (!onlyMouse && i != keys.Length)
                    continue
                held := []
                for j, k in keys
                    if (j != i)
                        held.Push(k)
                AddHotkey(a.id, trigger, held)
            }
        }
    }
}

Friendly(combo)
{
    names := Map("MButton", "Middle click", "LButton", "Left click", "RButton", "Right click",
        "XButton1", "Side button 1", "XButton2", "Side button 2",
        "WheelUp", "Scroll up", "WheelDown", "Scroll down", "LWin", "Win")
    text := ""
    for k in StrSplit(combo, "+")
        text .= (text ? " + " : "") (names.Has(k) ? names[k] : (StrLen(k) = 1 ? StrUpper(k) : k))
    return text
}

; Wait for the user to press the new buttons. Returns "" when cancelled
CaptureCombo()
{
    global capturing, wheelSeen
    list := ["Ctrl", "Alt", "Shift", "LWin", "LButton", "RButton", "MButton", "XButton1", "XButton2",
        "Space", "Tab", "CapsLock", "Insert", "Delete", "Home", "End", "PgUp", "PgDn",
        "Up", "Down", "Left", "Right", "NumpadAdd", "NumpadSub"]
    Loop 26
        list.Push(Chr(96 + A_Index))
    Loop 10
        list.Push(String(A_Index - 1))
    Loop 12
        list.Push("F" A_Index)

    capturing := true
    wheelSeen := ""
    KeyWait "LButton"
    HotIf (*) => capturing
    Hotkey "*WheelUp", (*) => SeeWheel("WheelUp"), "On"
    Hotkey "*WheelDown", (*) => SeeWheel("WheelDown"), "On"
    HotIf

    pressed := [], seen := Map(), result := "", start := A_TickCount
    while (A_TickCount - start < 10000)
    {
        if GetKeyState("Esc", "P")
            break
        down := false
        for k in list
        {
            if !GetKeyState(k, "P")
                continue
            down := true
            if !seen.Has(k)
                seen[k] := true, pressed.Push(k)
        }
        if wheelSeen
            pressed.Push(wheelSeen)
        if (wheelSeen || (pressed.Length && !down))
        {
            for k in pressed
                result .= (result ? "+" : "") k
            break
        }
        Sleep 10
    }
    capturing := false
    return result
}

SeeWheel(name)
{
    global wheelSeen
    wheelSeen := name
}

; Buttons that would make the PC hard to use are refused
Problem(id, combo)
{
    keys := StrSplit(combo, "+")
    if (keys.Length > 4)
        return "Use at most 4 buttons."
    if (keys.Length = 1 && (keys[1] ~= "^(LButton|RButton|Ctrl|Alt|Shift|LWin|Space|Tab|[a-z0-9])$"))
        return Friendly(combo) " alone cannot be used. Combine it with another button."
    for a in ACTIONS
        if (a.id != id && binds[a.id] = combo)
            return "Already used for: " a.text
    ; pressing a mouse pair must not fire another action with its first button
    for a in ACTIONS
    {
        if (a.id = id)
            continue
        other := StrSplit(binds[a.id], "+")
        single := keys.Length = 1 ? keys : other
        pair := keys.Length = 1 ? other : keys
        if (single.Length != 1 || pair.Length < 2 || !IsMouseKey(single[1]))
            continue
        onlyMouse := true, found := false
        for k in pair
        {
            if !IsMouseKey(k)
                onlyMouse := false
            if (k = single[1])
                found := true
        }
        if (onlyMouse && found)
            return Friendly(single[1]) " would clash with: " a.text
    }
    return ""
}

ChangeBind(id, *)
{
    for c in changeButtons
        c.Enabled := false
    bindTexts[id].Text := "Press now... (Esc = cancel)"
    combo := CaptureCombo()
    if combo
    {
        if reason := Problem(id, combo)
            MsgBox reason, "Screen Zoom", "Icon! Owner" settings.Hwnd
        else
        {
            binds[id] := combo
            RegWrite combo, "REG_SZ", SETKEY, id
            ApplyBinds()
        }
    }
    ShowBinds()
    for c in changeButtons
        c.Enabled := true
}

ResetBinds(*)
{
    for a in ACTIONS
    {
        binds[a.id] := a.def
        try RegDelete SETKEY, a.id
    }
    ApplyBinds()
    ShowBinds()
}

ShowBinds()
{
    for a in ACTIONS
        bindTexts[a.id].Text := Friendly(binds[a.id])
}

; ---------------------------------------------------------------------------
; App window, tray menu and "Start with Windows"
; ---------------------------------------------------------------------------
RUNKEY := "HKCU\Software\Microsoft\Windows\CurrentVersion\Run"
RUNNAME := "ScreenZoom"

StartupOn()
{
    return RegRead(RUNKEY, RUNNAME, "") != ""
}

ToggleStartup(*)
{
    if StartupOn()
        RegDelete RUNKEY, RUNNAME
    else
        RegWrite '"' A_ScriptFullPath '" /startup', "REG_SZ", RUNKEY, RUNNAME
    ShowStartupState()
}

ToggleIcon(*)
{
    global iconsOn
    iconsOn := !iconsOn
    RegWrite iconsOn ? 1 : 0, "REG_DWORD", ICONKEY, "CursorIcon"
    UpdateCursor()
    ShowIconState()
}

ShowIconState()
{
    sizeButton.Text := "Pointer size: " SIZES[sizeIndex].text
    iconButton.Text := "Zoom pointer: " (iconsOn ? "ON" : "OFF")
    if iconsOn
        A_TrayMenu.Check("Zoom pointer")
    else
        A_TrayMenu.Uncheck("Zoom pointer")
}

ChangeSize(*)
{
    global sizeIndex
    sizeIndex := Mod(sizeIndex, SIZES.Length) + 1
    RegWrite sizeIndex, "REG_DWORD", ICONKEY, "CursorSize"
    BuildCursors()
    UpdateCursor()
    ShowIconState()
}

ShowStartupState()
{
    startupButton.Text := "Start with Windows: " (StartupOn() ? "ON" : "OFF")
    if StartupOn()
        A_TrayMenu.Check("Start with Windows")
    else
        A_TrayMenu.Uncheck("Start with Windows")
}

ShowSettings(*)
{
    ShowStartupState()
    ShowIconState()
    ShowBinds()
    settings.Show()
}

settings := Gui("+AlwaysOnTop", "Screen Zoom")
; The X button and Esc only hide the window; the app keeps running in the tray
settings.OnEvent("Close", (*) => settings.Hide())
settings.OnEvent("Escape", (*) => capturing ? 0 : settings.Hide())
settings.SetFont("s10", "Segoe UI")
bindTexts := Map()
changeButtons := []
for a in ACTIONS
{
    settings.AddText("xm w100 h30 +0x200", a.text)
    bindTexts[a.id] := settings.AddText("x+6 w190 h30 +0x200", "")
    button := settings.AddButton("x+6 w74 h30", "Change")
    button.OnEvent("Click", ChangeBind.Bind(a.id))
    changeButtons.Push(button)
}
resetButton := settings.AddButton("xm w376 h30 y+10", "Reset buttons to default")
resetButton.OnEvent("Click", ResetBinds)
changeButtons.Push(resetButton)
iconButton := settings.AddButton("xm w376 h36 y+10", "Zoom pointer")
iconButton.OnEvent("Click", ToggleIcon)
sizeButton := settings.AddButton("xm w376 h36 y+10", "Pointer size")
sizeButton.OnEvent("Click", ChangeSize)
startupButton := settings.AddButton("xm w376 h36 y+10", "Start with Windows")
startupButton.OnEvent("Click", ToggleStartup)
settings.AddButton("xm w184 h32 y+10", "Hide").OnEvent("Click", (*) => settings.Hide())
settings.AddButton("x+8 w184 h32", "Exit").OnEvent("Click", (*) => ExitApp())

A_IconTip := "Screen Zoom"
A_TrayMenu.Delete()
A_TrayMenu.Add("Settings", ShowSettings)
A_TrayMenu.Add("Start with Windows", ToggleStartup)
A_TrayMenu.Add("Zoom pointer", ToggleIcon)
A_TrayMenu.Add()
A_TrayMenu.Add("Exit", (*) => ExitApp())
A_TrayMenu.Default := "Settings"
InitCursors()
LoadBinds()
ApplyBinds()
ShowStartupState()
ShowIconState()

; Opened by hand: show the window. Started with Windows: stay quietly in the tray
if !(A_Args.Length && A_Args[1] = "/startup")
    ShowSettings()
