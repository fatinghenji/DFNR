; -------------------------------
;          智能压枪助手 v2.2 (动态补偿+水平压枪版)
; -------------------------------
#NoEnv
#KeyHistory 0
#SingleInstance Force
SetBatchLines -1
Process, Priority,, High
SendMode Input

; 全局变量
global configFile := A_ScriptDir "\AutoFire.ini"
global lastFireTime := 0
global isFiring := false
global recoilActive := false
global recoilThread := false
global autoFireActive := false
global assistantEnabled := false
global shotCount := 0
global compensationStartTime := 0
global fireStartTime := 0  ; 新增：记录开火开始时间

; -------------------------------
;          权限检查与初始化
; -------------------------------
if not A_IsAdmin {
    try {
        Run *RunAs "%A_ScriptFullPath%"
        ExitApp
    } catch {
        MsgBox, 48, 权限不足, 需要管理员权限才能正常运行此程序。`n请右键以管理员身份运行。
        ExitApp
    }
}

; 初始化配置
InitializeConfig()

; -------------------------------
;          GUI 界面
; -------------------------------
CreateGUI()
GoSub, RefreshConfigs

; 添加系统托盘菜单
Menu, Tray, Add, 显示主界面, ShowMainWindow
Menu, Tray, Add, 退出程序, GuiClose
Menu, Tray, Default, 显示主界面
Menu, Tray, Icon
Menu, Tray, Tip, 智能压枪助手 v2.2 (动态补偿+水平压枪版)

return

; -------------------------------
;          托盘菜单事件
; -------------------------------
ShowMainWindow:
    Gui, Show, , 智能压枪助手 v2.2 (动态补偿+水平压枪版)
return

; -------------------------------
;          启用/禁用辅助热键
; -------------------------------
HotkeyToggle:
    assistantEnabled := !assistantEnabled
    ED := assistantEnabled
    GuiControl,, ED, %assistantEnabled%
    UpdateStatusDisplay()

    if (assistantEnabled) {
        ToolTip, 辅助功能已启用
    } else {
        ToolTip, 辅助功能已禁用
    }
    SetTimer, RemoveToolTip, 2000
return

RemoveToolTip:
    ToolTip
    SetTimer, RemoveToolTip, Off
return

; -------------------------------
;          屏息功能模块
; -------------------------------
~RButton::
    if (!ED || !assistantEnabled) {
        KeyWait, RButton
        return
    }

    if (breathHold = 1) {
        Send {Blind}{RControl Down}
    }

    KeyWait, RButton

    if (breathHold = 1) {
        Send {Blind}{RControl Up}
    }
return

; -------------------------------
;        半自动模式全自动开火（单独左键）
; -------------------------------
~LButton::
    if (!ED || !assistantEnabled || !SemiAutoMode || autoFireActive)
        return

    autoFireActive := true

    ; 参数计算
    Gui, Submit, NoHide
    fireInterval := Round(60000 / FireRate)
    baseRecoil := RecoilForce
    lastFireTime := A_TickCount - fireInterval

    ; 重置连发计数器
    shotCount := 0
    compensationStartTime := A_TickCount
    fireStartTime := A_TickCount  ; 记录开火开始时间

    while (GetKeyState("LButton", "P") && ED && assistantEnabled && SemiAutoMode) {
        if (A_TickCount - lastFireTime >= fireInterval) {
            ; 发送左键点击
            SendInput {Blind}{LButton Down}
            Sleep, % (fireInterval < 50) ? 5 : 10
            SendInput {Blind}{LButton Up}

            ; 计算垂直和水平压枪
            currentTime := (A_TickCount - fireStartTime) / 1000  ; 转换为秒
            verticalRecoil := CalculateDynamicRecoil(baseRecoil, ++shotCount, compensationStartTime)
            horizontalRecoil := CalculateHorizontalRecoil(currentTime)

            ; 应用压枪（垂直+水平）
            Random, randRecoilV, -0.5, 0.5
            Random, randRecoilH, -0.3, 0.3
            mouseXY(Round(horizontalRecoil + randRecoilH), Round(verticalRecoil * 0.9 + randRecoilV))

            lastFireTime := A_TickCount
        }
        Sleep, 1
    }

    autoFireActive := false
return

; -------------------------------
;        双模式核心逻辑（右键+左键）
; -------------------------------
~RButton & LButton::
    if (!ED || !assistantEnabled || isFiring)
        return

    isFiring := true

    ; 重置连发计数器
    shotCount := 0
    compensationStartTime := A_TickCount
    fireStartTime := A_TickCount  ; 记录开火开始时间

    if (SemiAutoMode) {
        ; 半自动模式 - 右键+左键：全自动开火
        Gui, Submit, NoHide
        fireInterval := Round(60000 / FireRate)
        baseRecoil := RecoilForce
        lastFireTime := A_TickCount - fireInterval

        SendInput {Blind}{LButton Down}
        while (GetKeyState("RButton", "P") && GetKeyState("LButton", "P") && ED && assistantEnabled && SemiAutoMode) {
            if (A_TickCount - lastFireTime >= fireInterval) {
                ; 发送左键点击
                SendInput {Blind}{LButton Up}
                Sleep, % (fireInterval < 50) ? 5 : 10
                SendInput {Blind}{LButton Down}

                ; 计算垂直和水平压枪
                currentTime := (A_TickCount - fireStartTime) / 1000  ; 转换为秒
                verticalRecoil := CalculateDynamicRecoil(baseRecoil, ++shotCount, compensationStartTime)
                horizontalRecoil := CalculateHorizontalRecoil(currentTime)

                ; 应用压枪（垂直+水平）
                Random, randRecoilV, -0.4, 0.4
                Random, randRecoilH, -0.3, 0.3
                mouseXY(Round(horizontalRecoil + randRecoilH), Round(verticalRecoil * 0.9 + randRecoilV))

                lastFireTime := A_TickCount
            }
            Sleep, 1
        }
        SendInput {Blind}{LButton Up}
    } else {
        ; 全自动模式 - 右键+左键：持续开火并处理后坐力
        SendInput {Blind}{LButton Down}

        Gui, Submit, NoHide
        fireInterval := Round(60000 / FireRate)
        baseRecoil := RecoilForce
        lastFireTime := A_TickCount - fireInterval

        while (GetKeyState("RButton", "P") && GetKeyState("LButton", "P") && ED && assistantEnabled && !SemiAutoMode) {
            if (A_TickCount - lastFireTime >= fireInterval) {
                ; 计算垂直和水平压枪
                currentTime := (A_TickCount - fireStartTime) / 1000  ; 转换为秒
                verticalRecoil := CalculateDynamicRecoil(baseRecoil, ++shotCount, compensationStartTime)
                horizontalRecoil := CalculateHorizontalRecoil(currentTime)

                ; 应用压枪（垂直+水平）
                Random, randRecoilV, -1, 1
                Random, randRecoilH, -0.5, 0.5
                mouseXY(Round(horizontalRecoil + randRecoilH), Round(verticalRecoil + randRecoilV))

                lastFireTime := A_TickCount
            }
            Sleep, 1
        }

        SendInput {Blind}{LButton Up}
    }

    isFiring := false
return

; -------------------------------
;          GUI 事件处理
; -------------------------------
CheckBox:
    Gui, Submit, NoHide
    assistantEnabled := ED
    UpdateStatusDisplay()

    if (ED = 1) {
        ToolTip, 辅助功能已启用
    } else {
        ToolTip, 辅助功能已禁用
    }
    SetTimer, RemoveToolTip, 2000
return

ButtonApplyChanges:
    ApplySettings()
return

RestoreDefaults:
    CreateDefaultConfig()
    LoadSettings()
    UpdateGUIDisplay()
    assistantEnabled := ED
    UpdateStatusDisplay()
    MsgBox, 64, 提示, 默认设置已恢复！
return

SaveConfig:
    SaveCurrentConfig()
return

LoadSelectedConfig:
    LoadSelectedConfiguration()
return

DeleteConfig:
    DeleteSelectedConfig()
return

RefreshConfigs:
    RefreshConfigList()
return

GuiClose:
    ExitApp

GuiEscape:
    Gui, Hide
return

; -------------------------------
;          核心功能函数
; -------------------------------

InitializeConfig() {
    global
    if (!FileExist(configFile)) {
        CreateDefaultConfig()
    }
    LoadSettings()
    assistantEnabled := ED
}

CreateGUI() {
    global
    Gui, Font, s10, Microsoft YaHei
    Gui, +ToolWindow +Resize

    ; 热键设置
    Gui, Add, Text, xm ym+5 w80, 热键：
    Gui, Add, Hotkey, x+5 yp-3 vHotkeyC w200, % HotkeyCC

    ; 射速设置
    Gui, Add, Text, xm y+15 w80, 射速(RPM)：
    Gui, Add, Edit, x+5 yp-3 vFireRate w200 Number, %FireRate%

    ; 垂直压枪力度
    Gui, Add, Text, xm y+15 w80, 基础压枪力度：
    Gui, Add, Edit, x+5 yp-3 vRecoilForce w200 Number, %RecoilForce%

    ; 动态补偿参数
    Gui, Add, GroupBox, xm y+15 w380 h80, 垂直动态补偿设置
    Gui, Add, Text, xp+10 yp+20 w100, 补偿时间(秒)：
    Gui, Add, Edit, x+5 yp-3 vCompensationTime w80, %CompensationTime%
    Gui, Add, Text, x+10 yp+3 w80, 补偿倍率：
    Gui, Add, Edit, x+5 yp-3 vCompensationRate w80, %CompensationRate%
    Gui, Add, Text, xm+10 y+5 w360 cGray, 说明：前 N 发子弹使用增强压枪，N = 补偿时间 × 射速 ÷ 60

    ; 新增：水平压枪设置
    Gui, Add, GroupBox, xm y+20 w380 h130, 水平压枪设置
    Gui, Add, Text, xp+10 yp+20 w100, 启动时刻(秒)：
    Gui, Add, Edit, x+5 yp-3 vHStartTime w60, %HStartTime%
    Gui, Add, Text, x+10 yp+3 w80, 终止时刻(秒)：
    Gui, Add, Edit, x+5 yp-3 vHEndTime w60, %HEndTime%
    Gui, Add, Text, xm+10 y+10 w100, 斜率k：
    Gui, Add, Edit, x+5 yp-3 vHK w60, %HK%
    Gui, Add, Text, x+10 yp+3 w100, 基础力度：
    Gui, Add, Edit, x+5 yp-3 vHRecoilForce w60, %HRecoilForce%
    Gui, Add, Text, xm+10 y+5 w360 cGray, 说明：力度 = 基础力度 + k × 时间，正值为右，负值为左

    ; 功能选项
    Gui, Add, CheckBox, xm y+15 vBreathHold Checked%breathHold%, 启用屏息
    Gui, Add, CheckBox, xm y+15 vSemiAutoMode Checked%semiAutoMode%, 半自动模式
    Gui, Add, CheckBox, xm y+20 vED gCheckBox Checked%ED%, 启用辅助

    ; 状态显示
    Gui, Add, Text, xm y+15 vStatusText, 状态：未启用

    ; 配置管理
    Gui, Add, Text, xm y+15 w80, 已存配置：
    Gui, Add, DropDownList, x+5 yp-3 vConfigList w150,
    Gui, Add, Button, x+5 yp w80 gLoadSelectedConfig, 加载选中
    Gui, Add, Button, x+5 yp w60 gRefreshConfigs, 刷新

    Gui, Add, Text, xm y+15 w80, 配置名称：
    Gui, Add, Edit, x+5 yp-3 vConfigName w150
    Gui, Add, Button, x+5 yp w60 gSaveConfig, 保存
    Gui, Add, Button, x+5 yp w60 gDeleteConfig, 删除

    ; 操作按钮
    Gui, Add, Button, xm y+15 w100 gButtonApplyChanges, 应用设置
    Gui, Add, Button, x+5 yp w100 gRestoreDefaults, 恢复默认

    Gui, Show, w400 h580, 智能压枪助手 v2.2 (动态补偿+水平压枪版)
}

; 垂直动态压枪力度计算函数
CalculateDynamicRecoil(baseRecoil, currentShot, startTime) {
    global CompensationTime, CompensationRate, FireRate

    compensationShots := Round(CompensationTime * FireRate / 60)

    if (currentShot <= compensationShots && CompensationTime > 0 && CompensationRate > 0) {
        return baseRecoil * CompensationRate
    }

    return baseRecoil
}

; 新增：水平压枪力度计算函数
CalculateHorizontalRecoil(currentTime) {
    global HStartTime, HEndTime, HK, HRecoilForce

    ; 检查是否在水平压枪时间范围内
    if (currentTime < HStartTime) {
        return 0  ; 未到启动时刻，不进行水平压枪
    }

    if (HEndTime > 0 && currentTime > HEndTime) {
        return 0  ; 超过终止时刻，停止水平压枪
    }

    ; 计算水平压枪力度：基础力度 + 斜率 × 时间
    horizontalForce := HRecoilForce + HK * (currentTime - HStartTime)

    return horizontalForce
}

ApplySettings() {
    global
    Gui, Submit, NoHide

    ; 参数验证
    ValidateParameter("FireRate", 100, 2000, 600)
    ValidateParameter("RecoilForce", 1, 15, 5)
    ValidateFloatParameter("CompensationTime", 0, 5, 0.5)
    ValidateFloatParameter("CompensationRate", 1, 3, 1.5)

    ; 新增：水平压枪参数验证
    ValidateFloatParameter("HStartTime", 0, 10, 0)
    ValidateFloatParameter("HEndTime", 0, 20, 0)
    ValidateFloatParameter("HK", -2, 2, 0)
    ValidateFloatParameter("HRecoilForce", -5, 5, 0)

    ; 热键更新
    if (HotkeyC != HotkeyCC) {
        try {
            Hotkey, %HotkeyCC%, HotkeyToggle, Off
            Hotkey, %HotkeyC%, HotkeyToggle, On
            HotkeyCC := HotkeyC
        } catch {
            MsgBox, 16, 错误, 热键设置失败，请检查热键格式！
            return
        }
    }

    SaveSettings()
    UpdateGUIDisplay()
    UpdateStatusDisplay()
    MsgBox, 64, 提示, 设置已应用！
}

UpdateGUIDisplay() {
    global
    GuiControl,, FireRate, %FireRate%
    GuiControl,, RecoilForce, %RecoilForce%
    GuiControl,, HotkeyC, %HotkeyCC%
    GuiControl,, CompensationTime, %CompensationTime%
    GuiControl,, CompensationRate, %CompensationRate%
    ; 新增：水平压枪参数更新
    GuiControl,, HStartTime, %HStartTime%
    GuiControl,, HEndTime, %HEndTime%
    GuiControl,, HK, %HK%
    GuiControl,, HRecoilForce, %HRecoilForce%
    GuiControl,, BreathHold, %breathHold%
    GuiControl,, SemiAutoMode, %semiAutoMode%
    GuiControl,, ED, %ED%
}

UpdateStatusDisplay() {
    global
    status := (ED = 1 && assistantEnabled) ? "已启用" : "未启用"
    mode := (SemiAutoMode = 1) ? "半自动" : "全自动"
    compensation := (CompensationTime > 0 && CompensationRate > 1) ? "动态补偿" : "标准"
    horizontal := (HRecoilForce != 0 || HK != 0) ? "水平压枪" : "纯垂直"
    GuiControl,, StatusText, 状态：%status% (%mode% - %compensation% - %horizontal%)
}

ValidateFloatParameter(paramName, min, max, default) {
    global
    paramValue := %paramName%

    if (paramValue = "" || paramValue is not number) {
        %paramName% := default
        return
    }

    paramValue := paramValue + 0
    if (paramValue < min || paramValue > max) {
        %paramName% := default
    }
}

ValidateParameter(paramName, min, max, default) {
    global
    paramValue := %paramName%

    if (paramValue = "" || paramValue is not integer) {
        %paramName% := default
        return
    }

    paramValue := paramValue + 0
    if (paramValue < min || paramValue > max) {
        %paramName% := default
    }
}

mouseXY(x, y) {
    DllCall("mouse_event", "UInt", 0x01, "Int", x, "Int", y, "UInt", 0, "UPtr", 0)
}

; -------------------------------
;          配置管理函数
; -------------------------------

CreateDefaultConfig() {
    global
    IniWrite, PgDn, %configFile%, Settings, Hotkey
    IniWrite, 600, %configFile%, Settings, FireRate
    IniWrite, 5, %configFile%, Settings, RecoilForce
    IniWrite, 0.5, %configFile%, Settings, CompensationTime
    IniWrite, 1.5, %configFile%, Settings, CompensationRate
    ; 新增：水平压枪默认参数
    IniWrite, 0, %configFile%, Settings, HStartTime
    IniWrite, 0, %configFile%, Settings, HEndTime
    IniWrite, 0, %configFile%, Settings, HK
    IniWrite, 0, %configFile%, Settings, HRecoilForce
    IniWrite, 0, %configFile%, Settings, BreathHold
    IniWrite, 0, %configFile%, Settings, SemiAutoMode
    IniWrite, 1, %configFile%, Settings, ED
}

LoadSettings() {
    global
    IniRead, HotkeyCC, %configFile%, Settings, Hotkey, PgDn
    IniRead, FireRate, %configFile%, Settings, FireRate, 600
    IniRead, RecoilForce, %configFile%, Settings, RecoilForce, 5
    IniRead, CompensationTime, %configFile%, Settings, CompensationTime, 0.5
    IniRead, CompensationRate, %configFile%, Settings, CompensationRate, 1.5
    ; 新增：水平压枪参数读取
    IniRead, HStartTime, %configFile%, Settings, HStartTime, 0
    IniRead, HEndTime, %configFile%, Settings, HEndTime, 0
    IniRead, HK, %configFile%, Settings, HK, 0
    IniRead, HRecoilForce, %configFile%, Settings, HRecoilForce, 0
    IniRead, breathHold, %configFile%, Settings, BreathHold, 0
    IniRead, semiAutoMode, %configFile%, Settings, SemiAutoMode, 0
    IniRead, ED, %configFile%, Settings, ED, 1

    ; 参数校验
    ValidateParameter("FireRate", 100, 2000, 600)
    ValidateParameter("RecoilForce", 1, 15, 5)
    ValidateFloatParameter("CompensationTime", 0, 5, 0.5)
    ValidateFloatParameter("CompensationRate", 1, 3, 1.5)
    ; 新增：水平压枪参数校验
    ValidateFloatParameter("HStartTime", 0, 10, 0)
    ValidateFloatParameter("HEndTime", 0, 20, 0)
    ValidateFloatParameter("HK", -2, 2, 0)
    ValidateFloatParameter("HRecoilForce", -5, 5, 0)
}

SaveSettings() {
    global
    IniWrite, %HotkeyCC%, %configFile%, Settings, Hotkey
    IniWrite, %FireRate%, %configFile%, Settings, FireRate
    IniWrite, %RecoilForce%, %configFile%, Settings, RecoilForce
    IniWrite, %CompensationTime%, %configFile%, Settings, CompensationTime
    IniWrite, %CompensationRate%, %configFile%, Settings, CompensationRate
    ; 新增：水平压枪参数保存
    IniWrite, %HStartTime%, %configFile%, Settings, HStartTime
    IniWrite, %HEndTime%, %configFile%, Settings, HEndTime
    IniWrite, %HK%, %configFile%, Settings, HK
    IniWrite, %HRecoilForce%, %configFile%, Settings, HRecoilForce
    IniWrite, %breathHold%, %configFile%, Settings, BreathHold
    IniWrite, %semiAutoMode%, %configFile%, Settings, SemiAutoMode
    IniWrite, %ED%, %configFile%, Settings, ED
}

SaveCurrentConfig() {
    global
    Gui, Submit, NoHide
    if (ConfigName = "") {
        MsgBox, 48, 提示, 请输入配置名称！
        return
    }

    IniWrite, %FireRate%, %configFile%, Config_%ConfigName%, FireRate
    IniWrite, %RecoilForce%, %configFile%, Config_%ConfigName%, RecoilForce
    IniWrite, %CompensationTime%, %configFile%, Config_%ConfigName%, CompensationTime
    IniWrite, %CompensationRate%, %configFile%, Config_%ConfigName%, CompensationRate
    ; 新增：水平压枪参数保存
    IniWrite, %HStartTime%, %configFile%, Config_%ConfigName%, HStartTime
    IniWrite, %HEndTime%, %configFile%, Config_%ConfigName%, HEndTime
    IniWrite, %HK%, %configFile%, Config_%ConfigName%, HK
    IniWrite, %HRecoilForce%, %configFile%, Config_%ConfigName%, HRecoilForce
    IniWrite, %HotkeyCC%, %configFile%, Config_%ConfigName%, Hotkey
    IniWrite, %breathHold%, %configFile%, Config_%ConfigName%, BreathHold
    IniWrite, %semiAutoMode%, %configFile%, Config_%ConfigName%, SemiAutoMode
    IniWrite, %ED%, %configFile%, Config_%ConfigName%, ED

    GoSub, RefreshConfigs
    MsgBox, 64, 提示, 配置 [%ConfigName%] 已保存！
}

LoadSelectedConfiguration() {
    global
    Gui, Submit, NoHide
    if (ConfigList = "") {
        return
    }

    configName := ConfigList
    IniRead, tempFireRate, %configFile%, Config_%configName%, FireRate, %FireRate%
    IniRead, tempRecoil, %configFile%, Config_%configName%, RecoilForce, %RecoilForce%
    IniRead, tempCompensationTime, %configFile%, Config_%configName%, CompensationTime, %CompensationTime%
    IniRead, tempCompensationRate, %configFile%, Config_%configName%, CompensationRate, %CompensationRate%
    ; 新增：水平压枪参数读取
    IniRead, tempHStartTime, %configFile%, Config_%configName%, HStartTime, %HStartTime%
    IniRead, tempHEndTime, %configFile%, Config_%configName%, HEndTime, %HEndTime%
    IniRead, tempHK, %configFile%, Config_%configName%, HK, %HK%
    IniRead, tempHRecoilForce, %configFile%, Config_%configName%, HRecoilForce, %HRecoilForce%
    IniRead, tempHotkey, %configFile%, Config_%configName%, Hotkey, %HotkeyCC%
    IniRead, tempBreathHold, %configFile%, Config_%configName%, BreathHold, %breathHold%
    IniRead, tempSemiAutoMode, %configFile%, Config_%configName%, SemiAutoMode, %semiAutoMode%
    IniRead, tempED, %configFile%, Config_%configName%, ED, %ED%

    if (tempFireRate = "ERROR") {
        MsgBox, 16, 错误, 未找到配置 [%configName%]！
        return
    }

    ; 更新界面
    GuiControl,, FireRate, %tempFireRate%
    GuiControl,, RecoilForce, %tempRecoil%
    GuiControl,, CompensationTime, %tempCompensationTime%
    GuiControl,, CompensationRate, %tempCompensationRate%
    ; 新增：水平压枪参数更新
    GuiControl,, HStartTime, %tempHStartTime%
    GuiControl,, HEndTime, %tempHEndTime%
    GuiControl,, HK, %tempHK%
    GuiControl,, HRecoilForce, %tempHRecoilForce%
    GuiControl,, HotkeyC, %tempHotkey%
    GuiControl,, BreathHold, %tempBreathHold%
    GuiControl,, SemiAutoMode, %tempSemiAutoMode%
    GuiControl,, ED, %tempED%

    ; 同步状态
    ED := tempED
    assistantEnabled := tempED

    GuiControl,, ConfigName, %configName%

    ; 更新热键
    if (tempHotkey != HotkeyCC) {
        try {
            Hotkey, %HotkeyCC%, HotkeyToggle, Off
            Hotkey, %tempHotkey%, HotkeyToggle, On
            HotkeyCC := tempHotkey
        } catch {
            ; 忽略热键错误
        }
    }

    ; 更新全局变量
    FireRate := tempFireRate
    RecoilForce := tempRecoil
    CompensationTime := tempCompensationTime
    CompensationRate := tempCompensationRate
    ; 新增：水平压枪参数更新
    HStartTime := tempHStartTime
    HEndTime := tempHEndTime
    HK := tempHK
    HRecoilForce := tempHRecoilForce
    breathHold := tempBreathHold
    semiAutoMode := tempSemiAutoMode

    UpdateStatusDisplay()
    MsgBox, 64, 提示, 配置 [%configName%] 已加载！
}

DeleteSelectedConfig() {
    global
    Gui, Submit, NoHide
    if (ConfigName = "" && ConfigList = "") {
        MsgBox, 48, 提示, 请选择要删除的配置！
        return
    }

    configToDelete := (ConfigName != "") ? ConfigName : ConfigList

    MsgBox, 36, 确认删除, 是否确定删除配置 [%configToDelete%]？
    IfMsgBox, Yes
    {
        IniDelete, %configFile%, Config_%configToDelete%
        GuiControl,, ConfigName,
        GoSub, RefreshConfigs
        MsgBox, 64, 提示, 配置 [%configToDelete%] 已删除！
    }
}

RefreshConfigList() {
    global
    local sections, configs =
    IniRead, sections, %configFile%

    if (sections != "ERROR") {
        Loop, Parse, sections, `n
        {
            if (InStr(A_LoopField, "Config_") = 1) {
                StringTrimLeft, configName, A_LoopField, 7
                configs .= configName . "|"
            }
        }
    }

    GuiControl,, ConfigList, |%configs%
}
