param([string]$NodePath = (Join-Path $PSScriptRoot 'runtime\node.exe'))

# Surface startup failures instead of silently exiting under a hidden window.
trap {
    $detail = $_.Exception.Message + "`n" + $_.ScriptStackTrace
    try { [IO.File]::WriteAllText((Join-Path $PSScriptRoot 'startup-error.log'), $detail, [Text.UTF8Encoding]::new($false)) } catch {}
    try { Add-Type -AssemblyName System.Windows.Forms; [void][Windows.Forms.MessageBox]::Show($detail, 'SAGI 启动失败') } catch {}
    exit 1
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# ---- palette: professional broadcast-control, low decoration ----
$C_BG   = [Drawing.Color]::FromArgb(13,17,23)
$C_PANEL= [Drawing.Color]::FromArgb(22,27,34)
$C_LINE = [Drawing.Color]::FromArgb(42,52,64)
$C_TEXT = [Drawing.Color]::FromArgb(230,232,235)
$C_MUT  = [Drawing.Color]::FromArgb(155,164,177)
$C_RED  = [Drawing.Color]::FromArgb(226,36,0)
$C_GREEN= [Drawing.Color]::FromArgb(63,185,80)
$C_GOLD = [Drawing.Color]::FromArgb(216,181,91)

$form = New-Object Windows.Forms.Form
$form.Text = 'SAGI BROADCAST'
$form.ClientSize = New-Object Drawing.Size(780, 700)
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$form.BackColor = $C_BG
$form.ForeColor = $C_TEXT
$form.Font = New-Object Drawing.Font('Microsoft YaHei', 9)

function New-Label($text, $x, $y, $w, $h, $color, $size, $bold) {
    $l = New-Object Windows.Forms.Label
    $l.Text = $text; $l.SetBounds($x, $y, $w, $h)
    $l.ForeColor = $color
    $f = New-Object Drawing.Font('Microsoft YaHei', $size, $(if ($bold) { [Drawing.FontStyle]::Bold } else { [Drawing.FontStyle]::Regular }))
    $l.Font = $f
    $form.Controls.Add($l); return $l
}
function New-Panel($x, $y, $w, $h) {
    $p = New-Object Windows.Forms.Panel
    $p.SetBounds($x, $y, $w, $h); $p.BackColor = $C_PANEL
    $p.BorderStyle = 'FixedSingle'
    $form.Controls.Add($p); return $p
}
function New-Button($text, $x, $y, $w, $h, $accent) {
    $b = New-Object Windows.Forms.Button
    $b.Text = $text; $b.SetBounds($x, $y, $w, $h)
    $b.FlatStyle = 'Flat'; $b.BackColor = $C_PANEL; $b.ForeColor = $(if ($accent) { $accent } else { $C_TEXT })
    $b.FlatAppearance.BorderColor = $C_LINE; $b.FlatAppearance.BorderSize = 1
    $b.Font = New-Object Drawing.Font('Microsoft YaHei', 9, [Drawing.FontStyle]::Bold)
    $form.Controls.Add($b); return $b
}
function New-Text($x, $y, $w, $h, $value, $readonly) {
    $t = New-Object Windows.Forms.TextBox
    $t.SetBounds($x, $y, $w, $h); $t.Text = $value
    $t.BackColor = $C_BG; $t.ForeColor = $C_TEXT; $t.BorderStyle = 'FixedSingle'
    if ($readonly) { $t.ReadOnly = $true }
    $form.Controls.Add($t); return $t
}

# ---- header ----
$dot = New-Label '●' 16 10 20 24 $C_RED 14 $true
$null = New-Label 'SAGI BROADCAST' 38 8 220 26 $C_TEXT 14 $true
$null = New-Label '本地导播控制台 · 离线优先' 262 12 300 22 $C_MUT 9 $false
$engineStateLabel = New-Label '引擎：未启动' 600 12 164 22 $C_MUT 9 $false

# ---- 1 比赛 ----
$null = New-Label '比赛' 16 44 100 20 $C_GOLD 10 $true
$null = New-Label '主队' 16 70 40 20 $C_MUT 9 $false
$homeBox = New-Text 60 68 150 24 '' $false
$null = New-Label '客队' 224 70 40 20 $C_MUT 9 $false
$awayBox = New-Text 268 68 150 24 '' $false
$matchScore = New-Label '— : —' 440 64 120 30 $C_TEXT 16 $true
$matchPeriod = New-Label '未开始' 560 70 200 22 $C_MUT 9 $false
$btnStart = New-Button '启动 / 继续上次比赛' 16 102 180 32 $C_GREEN
$btnNew = New-Button '创建新比赛' 204 102 120 32 $null
$btnBegin = New-Button '开始比赛' 332 102 100 32 $null
$btnEnd = New-Button '结束比赛' 440 102 100 32 $null
$btnNew.Enabled = $false; $btnBegin.Enabled = $false; $btnEnd.Enabled = $false
$null = New-Label '模板' 560 80 60 20 $C_MUT 9 $false
$template = New-Object Windows.Forms.ComboBox
$template.SetBounds(560, 102, 180, 28); $template.DropDownStyle = 'DropDownList'
[void]$template.Items.AddRange(@('标准 45×2', '青少年 30×2', '七人制 20×2', '自定义'))
$template.SelectedIndex = 0
$form.Controls.Add($template)

# ---- 2 手机控制 ----
$null = New-Label '手机控制' 16 150 120 20 $C_GOLD 10 $true
$phoneState = New-Label '未连接' 140 150 120 20 $C_MUT 9 $false
$btnPair = New-Button '连接手机' 16 176 120 32 $null
$btnPair.Enabled = $false
$null = New-Label '配对码' 150 182 60 20 $C_MUT 9 $false
$codeBox = New-Text 214 178 110 28 '' $true
$codeBox.Font = New-Object Drawing.Font('Consolas', 14, [Drawing.FontStyle]::Bold)
$null = New-Label '手机与电脑同一 Wi‑Fi，打开高级信息中的手机地址输入配对码。' 340 182 420 24 $C_MUT 8 $false

# ---- 3 vMix ----
$null = New-Label 'vMix' 16 224 100 20 $C_GOLD 10 $true
$vmixState = New-Label '未连接' 140 224 200 20 $C_MUT 9 $false
$btnVmixAdd = New-Button '自动创建 vMix 输入' 16 250 180 32 $null
$btnVmixAdd.Enabled = $false
$btnVmixRefresh = New-Button '刷新' 204 250 80 32 $null
$null = New-Label '若自动创建失败：vMix → Add Input → Browser，粘贴高级信息中的 Broadcast 地址（1920×1080）。' 300 254 460 28 $C_MUT 8 $false

# ---- 4 直播状态 ----
$null = New-Label '直播状态' 16 300 120 20 $C_GOLD 10 $true
$scoreOn = New-Button '显示比分牌' 16 326 120 30 $C_GREEN
$scoreOff = New-Button '隐藏比分牌' 144 326 120 30 $null
$scoreOn.Enabled = $false; $scoreOff.Enabled = $false
$livePhone = New-Label '手机：未连接' 280 330 120 22 $C_MUT 9 $false
$liveVmix = New-Label 'vMix：—' 400 330 110 22 $C_MUT 9 $false
$liveEngine = New-Label '引擎：—' 510 330 120 22 $C_MUT 9 $false
$liveData = New-Label '数据：—' 630 330 130 22 $C_MUT 9 $false

# ---- status line ----
$status = New-Label '首次使用：填写球队后点「启动 / 继续上次比赛」。已有比赛自动恢复。' 16 368 748 34 $C_MUT 9 $false

# ---- 高级设置 (toggle) ----
$btnAdv = New-Button '高级设置 / 技术信息' 16 408 180 28 $C_MUT
$advPanel = New-Object Windows.Forms.Panel
$advPanel.SetBounds(16, 442, 748, 246); $advPanel.BackColor = $C_PANEL; $advPanel.BorderStyle = 'FixedSingle'; $advPanel.Visible = $false
$form.Controls.Add($advPanel)
function Adv-Label($text, $x, $y, $w) { $l = New-Object Windows.Forms.Label; $l.Text = $text; $l.SetBounds($x, $y, $w, 20); $l.ForeColor = $C_MUT; $advPanel.Controls.Add($l); return $l }
function Adv-Text($x, $y, $w, $value) { $t = New-Object Windows.Forms.TextBox; $t.SetBounds($x, $y, $w, 22); $t.Text = $value; $t.ReadOnly = $true; $t.BackColor = $C_BG; $t.ForeColor = $C_TEXT; $t.BorderStyle = 'FixedSingle'; $advPanel.Controls.Add($t); return $t }
$null = Adv-Label '本机 LAN IP' 10 10 80
$lan = Adv-Text 96 8 130 '127.0.0.1'
$null = Adv-Label '手机地址' 240 10 60
$url = Adv-Text 306 8 430 ''
$null = Adv-Label 'Broadcast 地址' 10 40 90
$broadcastUrl = Adv-Text 106 38 630 ''
$null = Adv-Label 'vMix API' 10 70 80
$vmixApi = Adv-Text 96 68 200 'http://127.0.0.1:8088'
$null = Adv-Label '主摄像机输入号' 320 70 100
$camInput = New-Object Windows.Forms.TextBox; $camInput.SetBounds(424, 68, 40, 22); $camInput.Text = '1'; $camInput.BackColor = $C_BG; $camInput.ForeColor = $C_TEXT; $camInput.BorderStyle = 'FixedSingle'; $advPanel.Controls.Add($camInput)
$null = Adv-Label '副' 470 70 20
$cam2Input = New-Object Windows.Forms.TextBox; $cam2Input.SetBounds(492, 68, 40, 22); $cam2Input.Text = '2'; $cam2Input.BackColor = $C_BG; $cam2Input.ForeColor = $C_TEXT; $cam2Input.BorderStyle = 'FixedSingle'; $advPanel.Controls.Add($cam2Input)
$null = Adv-Label '主队色' 10 100 50
$homeColorBox = New-Object Windows.Forms.TextBox; $homeColorBox.SetBounds(64, 98, 80, 22); $homeColorBox.Text = '#1263c9'; $homeColorBox.BackColor = $C_BG; $homeColorBox.ForeColor = $C_TEXT; $homeColorBox.BorderStyle = 'FixedSingle'; $advPanel.Controls.Add($homeColorBox)
$null = Adv-Label '客队色' 160 100 50
$awayColorBox = New-Object Windows.Forms.TextBox; $awayColorBox.SetBounds(214, 98, 80, 22); $awayColorBox.Text = '#aa421c'; $awayColorBox.BackColor = $C_BG; $awayColorBox.ForeColor = $C_TEXT; $awayColorBox.BorderStyle = 'FixedSingle'; $advPanel.Controls.Add($awayColorBox)
$script:homeCrestData = ''; $script:awayCrestData = ''
$btnHomeCrest = New-Object Windows.Forms.Button; $btnHomeCrest.Text = '主队徽…'; $btnHomeCrest.SetBounds(320, 96, 90, 26); $btnHomeCrest.FlatStyle = 'Flat'; $btnHomeCrest.BackColor = $C_PANEL; $btnHomeCrest.ForeColor = $C_TEXT; $btnHomeCrest.FlatAppearance.BorderColor = $C_LINE; $advPanel.Controls.Add($btnHomeCrest)
$btnAwayCrest = New-Object Windows.Forms.Button; $btnAwayCrest.Text = '客队徽…'; $btnAwayCrest.SetBounds(420, 96, 90, 26); $btnAwayCrest.FlatStyle = 'Flat'; $btnAwayCrest.BackColor = $C_PANEL; $btnAwayCrest.ForeColor = $C_TEXT; $btnAwayCrest.FlatAppearance.BorderColor = $C_LINE; $advPanel.Controls.Add($btnAwayCrest)
$crestLabel = New-Object Windows.Forms.Label; $crestLabel.SetBounds(520, 100, 216, 22); $crestLabel.ForeColor = $C_MUT; $crestLabel.Text = '未选队徽'; $advPanel.Controls.Add($crestLabel)
function Read-Crest($which) {
    $dlg = New-Object Windows.Forms.OpenFileDialog
    $dlg.Filter = '队徽图片|*.png;*.jpg;*.jpeg;*.webp'
    if ($dlg.ShowDialog() -ne [Windows.Forms.DialogResult]::OK) { return }
    $bytes = [IO.File]::ReadAllBytes($dlg.FileName)
    if ($bytes.Length -gt 150000) { $status.Text = '队徽文件过大（>150KB），请压缩。'; return }
    $ext = [IO.Path]::GetExtension($dlg.FileName).ToLower()
    $mime = if ($ext -eq '.png') { 'image/png' } elseif ($ext -eq '.webp') { 'image/webp' } else { 'image/jpeg' }
    $data = 'data:' + $mime + ';base64,' + [Convert]::ToBase64String($bytes)
    if ($which -eq 'home') { $script:homeCrestData = $data } else { $script:awayCrestData = $data }
    $crestLabel.Text = '已选：' + [IO.Path]::GetFileName($dlg.FileName)
}
$btnHomeCrest.Add_Click({ Read-Crest 'home' })
$btnAwayCrest.Add_Click({ Read-Crest 'away' })
$btnExport = New-Object Windows.Forms.Button; $btnExport.Text = '导出比赛数据'; $btnExport.SetBounds(320, 66, 130, 26); $btnExport.FlatStyle = 'Flat'; $btnExport.BackColor = $C_PANEL; $btnExport.ForeColor = $C_TEXT; $btnExport.FlatAppearance.BorderColor = $C_LINE; $btnExport.Enabled = $false; $advPanel.Controls.Add($btnExport)
$btnLicense = New-Object Windows.Forms.Button; $btnLicense.Text = '刷新授权状态'; $btnLicense.SetBounds(460, 66, 130, 26); $btnLicense.FlatStyle = 'Flat'; $btnLicense.BackColor = $C_PANEL; $btnLicense.ForeColor = $C_TEXT; $btnLicense.FlatAppearance.BorderColor = $C_LINE; $btnLicense.Enabled = $false; $advPanel.Controls.Add($btnLicense)
$btnDiag = New-Object Windows.Forms.Button; $btnDiag.Text = '一键诊断包'; $btnDiag.SetBounds(600, 66, 130, 26); $btnDiag.FlatStyle = 'Flat'; $btnDiag.BackColor = $C_PANEL; $btnDiag.ForeColor = $C_TEXT; $btnDiag.FlatAppearance.BorderColor = $C_LINE; $btnDiag.Enabled = $false; $advPanel.Controls.Add($btnDiag)
$null = Adv-Label '主队简称' 10 130 60
$homeShortBox = New-Object Windows.Forms.TextBox; $homeShortBox.SetBounds(74, 128, 80, 22); $homeShortBox.BackColor = $C_BG; $homeShortBox.ForeColor = $C_TEXT; $homeShortBox.BorderStyle = 'FixedSingle'; $advPanel.Controls.Add($homeShortBox)
$null = Adv-Label '客队简称' 164 130 60
$awayShortBox = New-Object Windows.Forms.TextBox; $awayShortBox.SetBounds(228, 128, 80, 22); $awayShortBox.BackColor = $C_BG; $awayShortBox.ForeColor = $C_TEXT; $awayShortBox.BorderStyle = 'FixedSingle'; $advPanel.Controls.Add($awayShortBox)
$null = Adv-Label '主副色' 318 130 50
$homeSecBox = New-Object Windows.Forms.TextBox; $homeSecBox.SetBounds(372, 128, 70, 22); $homeSecBox.BackColor = $C_BG; $homeSecBox.ForeColor = $C_TEXT; $homeSecBox.BorderStyle = 'FixedSingle'; $advPanel.Controls.Add($homeSecBox)
$null = Adv-Label '客副色' 452 130 50
$awaySecBox = New-Object Windows.Forms.TextBox; $awaySecBox.SetBounds(506, 128, 70, 22); $awaySecBox.BackColor = $C_BG; $awaySecBox.ForeColor = $C_TEXT; $awaySecBox.BorderStyle = 'FixedSingle'; $advPanel.Controls.Add($awaySecBox)
$btnTeams = New-Object Windows.Forms.Button; $btnTeams.Text = '保存球队设置'; $btnTeams.SetBounds(586, 126, 144, 26); $btnTeams.FlatStyle = 'Flat'; $btnTeams.BackColor = $C_PANEL; $btnTeams.ForeColor = $C_GREEN; $btnTeams.FlatAppearance.BorderColor = $C_LINE; $btnTeams.Enabled = $false; $advPanel.Controls.Add($btnTeams)
# Color palette: pick team colors by swatch; HEX boxes stay advanced-only.
$null = Adv-Label '主队色板' 10 158 60
$null = Adv-Label '客队色板' 380 158 60
$paletteColors = @('#FFFFFF', '#E32619', '#1263c9', '#1D8348', '#FEBE10', '#141414')
$paletteNames = @('白', '红', '蓝', '绿', '黄', '黑')
$tip = New-Object Windows.Forms.ToolTip
$px = 74
for ($i = 0; $i -lt $paletteColors.Count; $i++) {
    $sw = New-Object Windows.Forms.Button; $sw.SetBounds($px, 156, 22, 22); $sw.Text = ''
    $sw.BackColor = [Drawing.ColorTranslator]::FromHtml($paletteColors[$i]); $sw.FlatStyle = 'Flat'
    $sw.FlatAppearance.BorderSize = 1; $sw.FlatAppearance.BorderColor = $C_LINE
    $tip.SetToolTip($sw, '主队 ' + $paletteNames[$i]); $advPanel.Controls.Add($sw)
    $sw.Add_Click({ $homeColorBox.Text = ('#{0:X2}{1:X2}{2:X2}' -f $this.BackColor.R, $this.BackColor.G, $this.BackColor.B) })
    $px += 26
}
$px = 444
for ($i = 0; $i -lt $paletteColors.Count; $i++) {
    $sw = New-Object Windows.Forms.Button; $sw.SetBounds($px, 156, 22, 22); $sw.Text = ''
    $sw.BackColor = [Drawing.ColorTranslator]::FromHtml($paletteColors[$i]); $sw.FlatStyle = 'Flat'
    $sw.FlatAppearance.BorderSize = 1; $sw.FlatAppearance.BorderColor = $C_LINE
    $tip.SetToolTip($sw, '客队 ' + $paletteNames[$i]); $advPanel.Controls.Add($sw)
    $sw.Add_Click({ $awayColorBox.Text = ('#{0:X2}{1:X2}{2:X2}' -f $this.BackColor.R, $this.BackColor.G, $this.BackColor.B) })
    $px += 26
}
$diagLabel = New-Object Windows.Forms.Label; $diagLabel.SetBounds(10, 186, 726, 44); $diagLabel.ForeColor = $C_MUT; $diagLabel.Text = '诊断：启动后显示引擎/日志/恢复信息。'; $advPanel.Controls.Add($diagLabel)

# Reuse by name: leaving a team-name box auto-loads shortName/colors/logo from the local library.
function Load-TeamFromLibrary($which) {
    if ($null -eq $script:sagiHost) { return }
    $name = $(if ($which -eq 'home') { $homeBox.Text } else { $awayBox.Text }).Trim()
    if (-not $name) { return }
    try {
        $r = Send-HostLine (@{ cmd = 'library-find'; name = $name } | ConvertTo-Json -Compress)
        if (-not $r.team) { return }
        $t = $r.team
        if ($which -eq 'home') {
            if ($t.shortName) { $homeShortBox.Text = $t.shortName }
            if ($t.primaryColor) { $homeColorBox.Text = $t.primaryColor }
            if ($t.secondaryColor) { $homeSecBox.Text = $t.secondaryColor }
            if ($t.logo) { $script:homeCrestData = $t.logo }
        } else {
            if ($t.shortName) { $awayShortBox.Text = $t.shortName }
            if ($t.primaryColor) { $awayColorBox.Text = $t.primaryColor }
            if ($t.secondaryColor) { $awaySecBox.Text = $t.secondaryColor }
            if ($t.logo) { $script:awayCrestData = $t.logo }
        }
        $crestLabel.Text = '队徽：球队库自动加载'
        $status.Text = '已从球队库加载「' + $name + '」的简称/颜色/队徽，无需重填。'
    } catch {}
}
$homeBox.Add_Leave({ Load-TeamFromLibrary 'home' })
$awayBox.Add_Leave({ Load-TeamFromLibrary 'away' })

# ================= protocol =================
# Human-readable errors: normal UI shows plain Chinese, never raw protocol codes.
function Format-Err($m) {
    $s = [string]$m
    $map = @{
        'INVALID_TEAM_NAME' = '球队名称不能为空';
        'INVALID_TEAMS' = '球队信息不完整';
        'STATE_READ_FAILED' = '引擎未就绪，请重试';
        'VMIX_ADD_INPUT_FAILED' = 'vMix 未连接，请先打开 vMix 再试';
        'START_MATCH_FAILED' = '当前状态不允许开始，请刷新后重试';
        'END_MATCH_FAILED' = '当前状态不允许结束，请刷新后重试';
        'NEW_MATCH_FAILED' = '创建新比赛被拒绝，请重试';
        'SET_TEAMS_FAILED' = '请检查球队名称/颜色后重试';
        '本地服务未回应' = '本地服务未回应，请重新点「启动」';
    }
    foreach ($k in $map.Keys) { if ($s.Contains($k)) { return $map[$k] } }
    if ($s -match '^[A-Z_]+') { return '操作未被接受，请刷新后重试（诊断码 ' + $s + '）' }
    return $s
}
function Read-HostReply {
    $pending = $script:sagiHost.StandardOutput.ReadLineAsync()
    if (!$pending.Wait(8000) -or $null -eq $pending.Result) { throw '本地服务未回应' }
    $reply = $pending.Result | ConvertFrom-Json -ErrorAction Stop
    if (!$reply.ok) { throw $reply.error }
    return $reply
}
function Send-HostLine($line) { $script:sagiHost.StandardInput.WriteLine($line); return Read-HostReply }
function Stop-SagiHost {
    if ($null -eq $script:sagiHost) { return }
    try { if (!$script:sagiHost.HasExited) { $script:sagiHost.StandardInput.Close(); if (!$script:sagiHost.WaitForExit(8000)) { $status.Text = '本地服务仍在关闭，请稍后重试。' } } }
    finally { $script:sagiHost.Dispose(); $script:sagiHost = $null }
}
function Get-LanIP {
    # Prefer the interface that owns the default route (the real LAN/Wi‑Fi uplink),
    # not a virtual/secondary adapter.
    try {
        $route = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop | Sort-Object RouteMetric | Select-Object -First 1
        if ($route) {
            $addr = Get-NetIPAddress -InterfaceIndex $route.ifIndex -AddressFamily IPv4 -ErrorAction Stop | Select-Object -First 1 -ExpandProperty IPAddress
            if ($addr) { return $addr }
        }
    } catch {}
    try {
        $ip = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction Stop | Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' -and $_.PrefixOrigin -ne 'WellKnown' } | Select-Object -First 1 -ExpandProperty IPAddress
        if ($ip) { return $ip }
    } catch {}
    return '127.0.0.1'
}
$lan.Text = Get-LanIP
$lan.ReadOnly = $false

function Set-RunningUI($on) {
    $btnPair.Enabled = $on; $btnVmixAdd.Enabled = $on; $btnVmixRefresh.Enabled = $on
    $scoreOn.Enabled = $on; $scoreOff.Enabled = $on; $btnExport.Enabled = $on; $btnLicense.Enabled = $on; $btnDiag.Enabled = $on; $btnTeams.Enabled = $on
    $btnNew.Enabled = $on; $btnBegin.Enabled = $on; $btnEnd.Enabled = $on
    $btnStart.Enabled = -not $on
}
function Refresh-State {
    if ($null -eq $script:sagiHost) { return }
    try {
        $r = Send-HostLine 'state'
        $s = $r.state
        $matchScore.Text = [string]$s.homeScore + ' : ' + [string]$s.awayScore
        $periods = @{ PRE = '赛前'; '1H' = '上半场'; HT = '中场'; '2H' = '下半场'; ET1 = '加时上'; ET_BREAK = '加时中场'; ET2 = '加时下'; PEN = '点球大战'; FT = '全场结束' }
        $matchPeriod.Text = $(if ($periods[[string]$s.period]) { $periods[[string]$s.period] } else { [string]$s.period })
        $liveData.Text = '数据：已保存'
        $liveEngine.Text = '引擎：正常'
        $liveEngine.ForeColor = $C_GREEN
    } catch { $liveEngine.Text = '引擎：异常'; $liveEngine.ForeColor = $C_RED }
    try {
        $v = Send-HostLine 'vmix-status'
        if ($v.vmix.connected) { $vmixState.Text = '已连接 ' + [string]$v.vmix.version; $vmixState.ForeColor = $C_GREEN; $liveVmix.Text = 'vMix：正常'; $liveVmix.ForeColor = $C_GREEN }
        else { $vmixState.Text = '未连接'; $vmixState.ForeColor = $C_MUT; $liveVmix.Text = 'vMix：异常'; $liveVmix.ForeColor = $C_RED }
    } catch {}
    try {
        $ph = Send-HostLine 'phones'
        if ($ph.phones -gt 0) { $livePhone.Text = '手机：已连接(' + $ph.phones + ')'; $livePhone.ForeColor = $C_GREEN; $phoneState.Text = '已连接'; $phoneState.ForeColor = $C_GREEN }
        else { $livePhone.Text = '手机：未连接'; $livePhone.ForeColor = $C_MUT }
    } catch {}
}

$btnStart.Add_Click({
    $btnStart.Enabled = $false
    try {
        $node = (Resolve-Path -LiteralPath $NodePath -ErrorAction Stop).Path
        $info = New-Object Diagnostics.ProcessStartInfo
        $info.FileName = $node
        $info.Arguments = '"' + (Join-Path $PSScriptRoot 'desktop-host.mjs') + '"'
        $info.UseShellExecute = $false; $info.CreateNoWindow = $true
        $info.RedirectStandardInput = $true; $info.RedirectStandardOutput = $true
        # Force UTF-8 on the Node pipe; default zh-CN console encoding (GBK) garbles Chinese.
        $utf8 = New-Object System.Text.UTF8Encoding($false)
        try { [Console]::InputEncoding = $utf8; [Console]::OutputEncoding = $utf8 } catch {}
        try { $info.StandardOutputEncoding = $utf8 } catch {}
        try { $info.StandardInputEncoding = $utf8 } catch {}
        $info.EnvironmentVariables['SAGI_DESKTOP_OPTIONS'] = (@{
            dataDir = (Join-Path $env:LOCALAPPDATA 'SAGI Broadcast\Match')
            lanHost = $lan.Text.Trim()
            vmix = @{ host = '127.0.0.1'; port = 8088; programInput = $camInput.Text.Trim(); cameras = @{ MAIN = $camInput.Text.Trim(); SECOND = $cam2Input.Text.Trim() } }
            meta = @{ fixtureId = [guid]::NewGuid().ToString(); home = $homeBox.Text; away = $awayBox.Text; homeColor = $homeColorBox.Text.Trim(); awayColor = $awayColorBox.Text.Trim(); homeCrest = $script:homeCrestData; awayCrest = $script:awayCrestData }
        } | ConvertTo-Json -Compress -Depth 4)
        $script:sagiHost = [Diagnostics.Process]::Start($info)
        $reply = Read-HostReply
        $url.Text = $reply.mobileUrl; $broadcastUrl.Text = $reply.broadcastUrl
        Set-RunningUI $true
        $engineStateLabel.Text = '引擎：运行中'; $engineStateLabel.ForeColor = $C_GREEN
        # Auto-resume: reflect authoritative identity; offer template only for a fresh match.
        try {
            $st = (Send-HostLine 'state').state
            $homeBox.Text = $st.home; $awayBox.Text = $st.away
            $homeShortBox.Text = $st.homeShort; $awayShortBox.Text = $st.awayShort
            $homeColorBox.Text = $st.homeColor; $awayColorBox.Text = $st.awayColor
            if ($st.period -eq 'PRE' -and $st.clock.elapsedSeconds -eq 0) {
                $hm = @{ '标准 45×2' = 45; '青少年 30×2' = 30; '七人制 20×2' = 20 }[$template.Text]
                if ($hm) { Send-HostLine (@{ cmd = 'SET_CLOCK_CONFIG'; halfMinutes = $hm; mode = 'cumulative' } | ConvertTo-Json -Compress) | Out-Null }
                $status.Text = '新比赛已就绪（模板：' + $template.Text + '）。手机扫码/输码连接。'
            } else {
                $status.Text = '发现未完成比赛，已自动恢复：' + $st.home + ' ' + $st.homeScore + ':' + $st.awayScore + ' ' + $st.away + '。'
            }
        } catch { $status.Text = '服务已启动。手机需连接同一局域网。' }
        Refresh-State
    } catch {
        Stop-SagiHost
        $status.Text = '启动失败：' + (Format-Err $_.Exception.Message)
        $btnStart.Enabled = $true
    }
})
$btnNew.Add_Click({
    if (-not $homeBox.Text.Trim() -or -not $awayBox.Text.Trim()) { $status.Text = '请先填写主队/客队名称。'; return }
    if ([Windows.Forms.MessageBox]::Show('清除当前比赛并开启「' + $homeBox.Text + ' vs ' + $awayBox.Text + '」？不可恢复。', '创建新比赛', 'YesNo', 'Warning') -ne 'Yes') { return }
    try { $r = Send-HostLine ('{"cmd":"new-match","home":' + (ConvertTo-Json $homeBox.Text.Trim()) + ',"away":' + (ConvertTo-Json $awayBox.Text.Trim()) + '}'); $status.Text = '已创建新比赛。'; Refresh-State }
    catch { $status.Text = '创建新比赛失败：' + (Format-Err $_.Exception.Message) }
})
$btnBegin.Add_Click({ try { Send-HostLine '{"cmd":"start-match"}' | Out-Null; $status.Text = '比赛已开始（上半场计时）。'; Refresh-State } catch { $status.Text = '开始比赛失败：' + (Format-Err $_.Exception.Message) } })
$btnEnd.Add_Click({ try { Send-HostLine '{"cmd":"end-match"}' | Out-Null; $status.Text = '比赛已结束。'; Refresh-State } catch { $status.Text = '结束比赛失败：' + (Format-Err $_.Exception.Message) } })
$btnPair.Add_Click({
    $codeBox.Clear()
    try { $codeBox.Text = (Send-HostLine 'pair').code; $phoneState.Text = '配对码已生成'; $phoneState.ForeColor = $C_GREEN; $livePhone.Text = '手机：待输入'; $status.Text = '请在手机页面输入配对码。' }
    catch { Set-RunningUI $false; Stop-SagiHost; $url.Clear(); $broadcastUrl.Clear(); $btnStart.Enabled = $true; $status.Text = '配对失败：' + (Format-Err $_.Exception.Message) }
})
$btnVmixAdd.Add_Click({ try { $r = Send-HostLine '{"cmd":"vmix-add-input"}'; $status.Text = $(if ($r.ok) { '已请求 vMix 创建 Browser 输入。' } else { '自动创建失败，请按提示手动添加。' }); Refresh-State } catch { $status.Text = '自动创建 vMix 输入失败：' + (Format-Err $_.Exception.Message) } })
$btnVmixRefresh.Add_Click({ Refresh-State })
function Set-ScoreboardOutput($command) {
    try { Send-HostLine $command | Out-Null; $status.Text = $(if ($command -eq 'scoreboard-on') { '比分牌已显示。' } else { '比分牌已隐藏。' }) }
    catch { $status.Text = '比分牌操作失败：' + (Format-Err $_.Exception.Message) }
}
$scoreOn.Add_Click({ Set-ScoreboardOutput 'scoreboard-on' })
$scoreOff.Add_Click({ Set-ScoreboardOutput 'scoreboard-off' })
$btnExport.Add_Click({
    try {
        $reply = Send-HostLine 'export'
        $dialog = New-Object Windows.Forms.SaveFileDialog
        $dialog.Filter = 'JSON 比赛数据|*.json'
        $dialog.FileName = 'sagi-match-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json'
        if ($dialog.ShowDialog() -eq [Windows.Forms.DialogResult]::OK) {
            [IO.File]::WriteAllText($dialog.FileName, ($reply.export | ConvertTo-Json -Depth 12), [Text.UTF8Encoding]::new($false))
            $status.Text = '比赛数据已导出：' + $dialog.FileName
        }
    } catch { $status.Text = '导出失败：' + (Format-Err $_.Exception.Message) }
})
function Show-License {
    try {
        $reply = Send-HostLine 'license'
        $map = @{ licensed = '已授权'; grace = '离线宽限期'; expired = '授权过期'; unlicensed = '未授权' }
        $label = $map[[string]$reply.license.status]; if (-not $label) { $label = [string]$reply.license.status }
        $diagLabel.Text = '授权：' + $label + '（' + [string]$reply.license.reason + '）。授权不影响比赛进行。'
    } catch { $diagLabel.Text = '授权状态读取失败。' }
}
$btnLicense.Add_Click({ Show-License })
$btnDiag.Add_Click({
    try {
        $reply = Send-HostLine 'diagnostics'
        $dialog = New-Object Windows.Forms.SaveFileDialog
        $dialog.Filter = '诊断包 JSON|*.json'
        $dialog.FileName = 'sagi-diagnostics-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json'
        if ($dialog.ShowDialog() -eq [Windows.Forms.DialogResult]::OK) {
            [IO.File]::WriteAllText($dialog.FileName, ($reply.diagnostics | ConvertTo-Json -Depth 8), [Text.UTF8Encoding]::new($false))
            $status.Text = '诊断包已保存（不含密钥）：' + $dialog.FileName
        }
    } catch { $status.Text = '诊断包生成失败：' + (Format-Err $_.Exception.Message) }
})
$btnTeams.Add_Click({
    try {
        $teams = @{
            home = @{ name = $homeBox.Text; shortName = $homeShortBox.Text; primaryColor = $homeColorBox.Text; secondaryColor = $homeSecBox.Text }
            away = @{ name = $awayBox.Text; shortName = $awayShortBox.Text; primaryColor = $awayColorBox.Text; secondaryColor = $awaySecBox.Text }
        }
        if ($script:homeCrestData) { $teams.home.logo = $script:homeCrestData }
        if ($script:awayCrestData) { $teams.away.logo = $script:awayCrestData }
        $payload = @{ cmd = 'SET_TEAMS' } + $teams
        $reply = Send-HostLine ($payload | ConvertTo-Json -Depth 6 -Compress)
        $status.Text = '球队设置已保存到权威比赛状态，手机/广播自动同步。'
    } catch { $status.Text = '保存球队设置失败：' + (Format-Err $_.Exception.Message) }
})
$btnAdv.Add_Click({ $advPanel.Visible = -not $advPanel.Visible })
$timer = New-Object Windows.Forms.Timer
$timer.Interval = 3000
$timer.Add_Tick({ Refresh-State })
$form.Add_Shown({ $timer.Start() })
$form.Add_FormClosed({ $timer.Stop(); Stop-SagiHost })
[void]$form.ShowDialog()