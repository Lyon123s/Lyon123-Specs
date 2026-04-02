#Requires -Version 5.1
<#
.NOTES
    Author  : Lyon
    Project : 123Config — Specs
    Version : 1.0
    Contact : discord.gg/123config
#>

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase

# ============================================================
# DATA GATHERING
# ============================================================

function Get-Specs {
    $s = [ordered]@{}

    # CPU
    try {
        $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
        $s["CPU"] = [ordered]@{
            "Name"          = $cpu.Name.Trim()
            "Cores"         = "$($cpu.NumberOfCores) Cores / $($cpu.NumberOfLogicalProcessors) Threads"
            "Base Clock"    = "$([math]::Round($cpu.MaxClockSpeed / 1000, 2)) GHz"
            "Architecture"  = $cpu.Architecture -replace "^0$","x86" -replace "^9$","x64" -replace "^12$","ARM64"
            "Socket"        = $cpu.SocketDesignation
            "L2 Cache"      = "$([math]::Round($cpu.L2CacheSize / 1024, 1)) MB"
            "L3 Cache"      = "$([math]::Round($cpu.L3CacheSize / 1024, 1)) MB"
        }
    } catch { $s["CPU"] = [ordered]@{ "Error" = "Could not read CPU info" } }

    # GPU
    try {
        $gpus = Get-CimInstance Win32_VideoController | Where-Object { $_.AdapterRAM -gt 0 -or $_.Name -notmatch "Microsoft" }
        $gpuData = [ordered]@{}
        $i = 1
        foreach ($gpu in $gpus) {
            $vram = if ($gpu.AdapterRAM) { "$([math]::Round($gpu.AdapterRAM / 1GB, 0)) GB" } else { "N/A" }
            $res  = if ($gpu.CurrentHorizontalResolution) { "$($gpu.CurrentHorizontalResolution)x$($gpu.CurrentVerticalResolution) @ $($gpu.CurrentRefreshRate)Hz" } else { "N/A" }
            $prefix = if ($gpus.Count -gt 1) { "GPU $i — " } else { "" }
            $gpuData["${prefix}Name"]       = $gpu.Name
            $gpuData["${prefix}VRAM"]       = $vram
            $gpuData["${prefix}Resolution"] = $res
            $gpuData["${prefix}Driver"]     = $gpu.DriverVersion
            $i++
        }
        $s["GPU"] = $gpuData
    } catch { $s["GPU"] = [ordered]@{ "Error" = "Could not read GPU info" } }

    # RAM
    try {
        $ramModules = Get-CimInstance Win32_PhysicalMemory
        $totalGB    = [math]::Round(($ramModules | Measure-Object -Property Capacity -Sum).Sum / 1GB, 0)
        $speed      = ($ramModules | Select-Object -First 1).Speed
        $type       = switch (($ramModules | Select-Object -First 1).MemoryType) {
            20 {"DDR"} 21 {"DDR2"} 24 {"DDR3"} 26 {"DDR4"} 34 {"DDR5"} default {"DDR"}
        }
        $slots      = $ramModules.Count
        $formFactor = switch (($ramModules | Select-Object -First 1).FormFactor) {
            8 {"DIMM"} 12 {"SO-DIMM"} default {"Unknown"}
        }
        $s["RAM"] = [ordered]@{
            "Total"      = "$totalGB GB"
            "Type"       = "$type @ $($speed) MHz"
            "Slots Used" = "$slots slot(s)"
            "Form Factor"= $formFactor
            "Channels"   = if ($slots -ge 2) { "Dual Channel (likely)" } else { "Single Channel" }
        }
        # Per-module detail
        $m = 1
        foreach ($mod in $ramModules) {
            $modGB   = [math]::Round($mod.Capacity / 1GB, 0)
            $modMfr  = if ($mod.Manufacturer -and $mod.Manufacturer.Trim() -ne "") { $mod.Manufacturer.Trim() } else { "Unknown" }
            $s["RAM"]["Slot $m"] = "$modGB GB — $modMfr"
            $m++
        }
    } catch { $s["RAM"] = [ordered]@{ "Error" = "Could not read RAM info" } }

    # Motherboard
    try {
        $mb  = Get-CimInstance Win32_BaseBoard | Select-Object -First 1
        $bio = Get-CimInstance Win32_BIOS      | Select-Object -First 1
        $s["Motherboard"] = [ordered]@{
            "Manufacturer" = $mb.Manufacturer.Trim()
            "Model"        = $mb.Product.Trim()
            "BIOS Version" = $bio.SMBIOSBIOSVersion
            "BIOS Date"    = $bio.ReleaseDate.ToString("yyyy-MM-dd")
        }
    } catch { $s["Motherboard"] = [ordered]@{ "Error" = "Could not read Motherboard info" } }

    # Storage
    try {
        $disks = Get-CimInstance Win32_DiskDrive
        $diskData = [ordered]@{}
        $i = 1
        foreach ($disk in $disks) {
            $sizeGB  = [math]::Round($disk.Size / 1GB, 0)
            $isSSD   = $disk.MediaType -match "SSD|Solid" -or $disk.Model -match "SSD|NVMe|M\.2"
            $type    = if ($isSSD) { "SSD/NVMe" } else { "HDD" }
            $diskData["Disk $i"] = "$($disk.Model.Trim()) — $sizeGB GB ($type)"
            $i++
        }
        $s["Storage"] = $diskData
    } catch { $s["Storage"] = [ordered]@{ "Error" = "Could not read disk info" } }

    # Network
    try {
        $nics = Get-CimInstance Win32_NetworkAdapter | Where-Object { $_.PhysicalAdapter -eq $true -and $_.NetEnabled -ne $null }
        $nicData = [ordered]@{}
        $i = 1
        foreach ($nic in $nics) {
            $nicData["Adapter $i"] = $nic.Name
            $i++
        }
        if ($nicData.Count -eq 0) { $nicData["Info"] = "No physical adapters found" }
        $s["Network"] = $nicData
    } catch { $s["Network"] = [ordered]@{ "Error" = "Could not read network info" } }

    # OS
    try {
        $os   = Get-CimInstance Win32_OperatingSystem
        $uptime = (Get-Date) - $os.LastBootUpTime
        $s["OS"] = [ordered]@{
            "Name"         = $os.Caption
            "Version"      = $os.Version
            "Build"        = $os.BuildNumber
            "Architecture" = $os.OSArchitecture
            "Install Date" = $os.InstallDate.ToString("yyyy-MM-dd")
            "Uptime"       = "$([int]$uptime.TotalHours)h $($uptime.Minutes)m"
            "Last Boot"    = $os.LastBootUpTime.ToString("yyyy-MM-dd HH:mm")
        }
    } catch { $s["OS"] = [ordered]@{ "Error" = "Could not read OS info" } }

    # Power Plan
    try {
        $plan = powercfg /getactivescheme 2>$null
        if ($plan -match "\((.+)\)") { $planName = $Matches[1] } else { $planName = "Unknown" }
        $s["Power"] = [ordered]@{ "Active Plan" = $planName }
    } catch { $s["Power"] = [ordered]@{ "Active Plan" = "Unknown" } }

    return $s
}

# ============================================================
# XAML
# ============================================================

[xml]$XAML = @"
<Window
    xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
    xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
    Title="123Config — Specs" Width="780" Height="620"
    MinWidth="600" MinHeight="400"
    WindowStartupLocation="CenterScreen"
    Background="#09090B" FontFamily="Segoe UI">

    <Window.Resources>
        <Style x:Key="CatBtn" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#555555"/>
            <Setter Property="FontSize" Value="11"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="FontFamily" Value="Consolas"/>
            <Setter Property="Padding" Value="14,8"/>
            <Setter Property="BorderThickness" Value="0,0,0,2"/>
            <Setter Property="BorderBrush" Value="Transparent"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="Bd" Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter Property="Foreground" Value="#AAAAAA"/>
                                <Setter TargetName="Bd" Property="Background" Value="#111114"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="CopyBtn" TargetType="Button">
            <Setter Property="Background" Value="#141418"/>
            <Setter Property="Foreground" Value="#555555"/>
            <Setter Property="FontSize" Value="11"/>
            <Setter Property="Padding" Value="14,8"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="BorderBrush" Value="#222226"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="Bd" Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="4" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="Bd" Property="Background" Value="#1E1E24"/>
                                <Setter TargetName="Bd" Property="BorderBrush" Value="#00FF87"/>
                                <Setter Property="Foreground" Value="#00FF87"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="Bd" Property="Background" Value="#001810"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style TargetType="ScrollBar">
            <Setter Property="Width" Value="4"/>
            <Setter Property="Background" Value="Transparent"/>
        </Style>
    </Window.Resources>

    <Grid>
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>

        <!-- HEADER -->
        <Border Grid.Row="0" Background="#0C0C0F" Padding="22,14,22,14">
            <Grid>
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <StackPanel>
                    <StackPanel Orientation="Horizontal">
                        <TextBlock Text="123" Foreground="#00FF87" FontSize="20" FontWeight="Bold" FontFamily="Consolas"/>
                        <TextBlock Text="Config" Foreground="#DDDDDD" FontSize="20" FontWeight="Bold" FontFamily="Consolas"/>
                        <TextBlock Text="  Specs" Foreground="#333333" FontSize="14" VerticalAlignment="Bottom" Margin="6,0,0,2"/>
                    </StackPanel>
                    <TextBlock Text="Made by Lyon  •  discord.gg/123config" Foreground="#2A2A2A" FontSize="10" Margin="0,3,0,0"/>
                </StackPanel>
                <Border Grid.Column="1" VerticalAlignment="Center">
                    <TextBlock x:Name="ScanLabel" Text="Scanning..." Foreground="#00FF87" FontSize="10" FontFamily="Consolas"/>
                </Border>
            </Grid>
        </Border>

        <Border Grid.Row="1" Height="1" Background="#161618"/>

        <!-- CATEGORY NAV -->
        <Border Grid.Row="2" Background="#0C0C0F" BorderThickness="0,0,0,1" BorderBrush="#161618">
            <StackPanel x:Name="NavPanel" Orientation="Horizontal"/>
        </Border>

        <!-- CONTENT -->
        <ScrollViewer Grid.Row="3" VerticalScrollBarVisibility="Auto" Background="#09090B">
            <StackPanel x:Name="ContentPanel" Margin="24,20,24,20"/>
        </ScrollViewer>

        <!-- FOOTER -->
        <Border Grid.Row="4" Background="#0C0C0F" BorderThickness="0,1,0,0" BorderBrush="#161618" Padding="22,10">
            <Grid>
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <TextBlock x:Name="FooterText" Foreground="#2A2A2A" FontSize="10" FontFamily="Consolas" VerticalAlignment="Center"/>
                <Button Grid.Column="1" x:Name="BtnCopy" Content="Copy to Clipboard" Style="{StaticResource CopyBtn}"/>
            </Grid>
        </Border>
    </Grid>
</Window>
"@

$reader  = [System.Xml.XmlNodeReader]::new($XAML)
$Window  = [Windows.Markup.XamlReader]::Load($reader)
$bc      = [Windows.Media.BrushConverter]::new()

$NavPanel     = $Window.FindName("NavPanel")
$ContentPanel = $Window.FindName("ContentPanel")
$ScanLabel    = $Window.FindName("ScanLabel")
$FooterText   = $Window.FindName("FooterText")
$BtnCopy      = $Window.FindName("BtnCopy")

# ============================================================
# CATEGORY ICONS
# ============================================================

$CAT_ICONS = @{
    "CPU"         = "⬡"
    "GPU"         = "▣"
    "RAM"         = "≡"
    "Motherboard" = "⊞"
    "Storage"     = "◫"
    "Network"     = "◈"
    "OS"          = "⊙"
    "Power"       = "⚡"
}

$CAT_COLORS = @{
    "CPU"         = "#60A5FA"
    "GPU"         = "#A78BFA"
    "RAM"         = "#34D399"
    "Motherboard" = "#FBBF24"
    "Storage"     = "#F87171"
    "Network"     = "#38BDF8"
    "OS"          = "#00FF87"
    "Power"       = "#FB923C"
}

# ============================================================
# BUILD UI FUNCTIONS
# ============================================================

$AllSpecs    = $null
$ActiveCat   = $null
$NavButtons  = @{}

function Build-Row($label, $value, $accentColor) {
    $row = [System.Windows.Controls.Grid]::new()
    $row.Margin = [System.Windows.Thickness]::new(0,0,0,1)
    $c0 = [System.Windows.Controls.ColumnDefinition]::new(); $c0.Width = [System.Windows.GridLength]::new(180)
    $c1 = [System.Windows.Controls.ColumnDefinition]::new(); $c1.Width = [System.Windows.GridLength]::new(1,[System.Windows.GridUnitType]::Star)
    $row.ColumnDefinitions.Add($c0); $row.ColumnDefinitions.Add($c1)

    $bg = [System.Windows.Controls.Border]::new()
    $bg.Background = $bc.ConvertFromString("#0E0E12")
    $bg.Padding = [System.Windows.Thickness]::new(14,9,14,9)
    [System.Windows.Controls.Grid]::SetColumnSpan($bg, 2)
    $row.Children.Add($bg) | Out-Null

    $lbl = [System.Windows.Controls.TextBlock]::new()
    $lbl.Text = $label
    $lbl.Foreground = $bc.ConvertFromString("#444455")
    $lbl.FontSize = 11
    $lbl.FontFamily = [System.Windows.Media.FontFamily]::new("Consolas")
    $lbl.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $lbl.Margin = [System.Windows.Thickness]::new(14,9,0,9)
    [System.Windows.Controls.Grid]::SetColumn($lbl, 0)
    $row.Children.Add($lbl) | Out-Null

    $val = [System.Windows.Controls.TextBlock]::new()
    $val.Text = $value
    $val.Foreground = $bc.ConvertFromString("#CCCCDD")
    $val.FontSize = 12
    $val.TextWrapping = [System.Windows.TextWrapping]::Wrap
    $val.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $val.Margin = [System.Windows.Thickness]::new(0,9,14,9)
    [System.Windows.Controls.Grid]::SetColumn($val, 1)
    $row.Children.Add($val) | Out-Null

    # Left accent bar
    $accent = [System.Windows.Controls.Border]::new()
    $accent.Width = 2
    $accent.Background = $bc.ConvertFromString($accentColor)
    $accent.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Left
    $accent.Margin = [System.Windows.Thickness]::new(0,1,0,1)
    [System.Windows.Controls.Grid]::SetColumnSpan($accent, 2)
    $row.Children.Add($accent) | Out-Null

    return $row
}

function Show-Category($catName) {
    $ContentPanel.Children.Clear()
    $script:ActiveCat = $catName

    # Update nav button styles
    foreach ($kvp in $NavButtons.GetEnumerator()) {
        if ($kvp.Key -eq $catName) {
            $kvp.Value.Foreground = $bc.ConvertFromString($CAT_COLORS[$catName])
            $kvp.Value.BorderBrush = $bc.ConvertFromString($CAT_COLORS[$catName])
        } else {
            $kvp.Value.Foreground = $bc.ConvertFromString("#444444")
            $kvp.Value.BorderBrush = $bc.ConvertFromString("Transparent")
        }
    }

    $color = $CAT_COLORS[$catName]
    $icon  = $CAT_ICONS[$catName]
    $data  = $AllSpecs[$catName]

    # Section header
    $hdr = [System.Windows.Controls.StackPanel]::new()
    $hdr.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $hdr.Margin = [System.Windows.Thickness]::new(0,0,0,16)

    $iconTb = [System.Windows.Controls.TextBlock]::new()
    $iconTb.Text = $icon
    $iconTb.Foreground = $bc.ConvertFromString($color)
    $iconTb.FontSize = 20
    $iconTb.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $iconTb.Margin = [System.Windows.Thickness]::new(0,0,12,0)

    $nameTb = [System.Windows.Controls.TextBlock]::new()
    $nameTb.Text = $catName.ToUpper()
    $nameTb.Foreground = $bc.ConvertFromString($color)
    $nameTb.FontSize = 16
    $nameTb.FontWeight = [System.Windows.FontWeights]::Bold
    $nameTb.FontFamily = [System.Windows.Media.FontFamily]::new("Consolas")
    $nameTb.VerticalAlignment = [System.Windows.VerticalAlignment]::Center

    $hdr.Children.Add($iconTb) | Out-Null
    $hdr.Children.Add($nameTb) | Out-Null
    $ContentPanel.Children.Add($hdr) | Out-Null

    # Card container
    $card = [System.Windows.Controls.Border]::new()
    $card.BorderThickness = [System.Windows.Thickness]::new(1)
    $card.BorderBrush = $bc.ConvertFromString("#1A1A22")
    $card.CornerRadius = [System.Windows.CornerRadius]::new(6)
    $card.ClipToBounds = $true

    $cardStack = [System.Windows.Controls.StackPanel]::new()

    $rowIndex = 0
    foreach ($key in $data.Keys) {
        $rowBg = if ($rowIndex % 2 -eq 0) { "#0E0E12" } else { "#0B0B0F" }
        $r = Build-Row $key $data[$key] $color
        # alternate row bg
        ($r.Children | Where-Object { $_ -is [System.Windows.Controls.Border] -and $_.Background -ne $null } | Select-Object -First 1).Background = $bc.ConvertFromString($rowBg)
        $cardStack.Children.Add($r) | Out-Null
        $rowIndex++
    }

    $card.Child = $cardStack
    $ContentPanel.Children.Add($card) | Out-Null
}

function Build-CopyText {
    $lines = @("=== 123Config Specs — discord.gg/123config ===", "")
    foreach ($cat in $AllSpecs.Keys) {
        $lines += "[$cat]"
        foreach ($key in $AllSpecs[$cat].Keys) {
            $lines += "  $key : $($AllSpecs[$cat][$key])"
        }
        $lines += ""
    }
    return $lines -join "`r`n"
}

# ============================================================
# LOAD & BUILD
# ============================================================

$Window.Add_ContentRendered({
    $script:AllSpecs = Get-Specs

    # Build nav buttons
    foreach ($cat in $AllSpecs.Keys) {
        $icon  = $CAT_ICONS[$cat]
        $color = $CAT_COLORS[$cat]

        $btn = [System.Windows.Controls.Button]::new()
        $btn.Content    = "$icon  $cat"
        $btn.Style      = $Window.Resources["CatBtn"]
        $btn.Tag        = $cat
        $btn.Foreground = $bc.ConvertFromString("#444444")
        $btn.BorderBrush= $bc.ConvertFromString("Transparent")

        $cat_local = $cat
        $btn.Add_Click({ param($s,$e); Show-Category $s.Tag })

        $NavPanel.Children.Add($btn) | Out-Null
        $NavButtons[$cat] = $btn
    }

    # Show CPU first
    Show-Category "CPU"
    $ScanLabel.Text = "✓  Ready"
    $ScanLabel.Foreground = $bc.ConvertFromString("#00FF87")

    # Footer
    try {
        $cpu = (Get-CimInstance Win32_Processor | Select-Object -First 1).Name.Trim()
        $os  = (Get-CimInstance Win32_OperatingSystem).Caption
        $FooterText.Text = "$cpu  •  $os"
    } catch {}
})

$BtnCopy.Add_Click({
    $text = Build-CopyText
    [System.Windows.Clipboard]::SetText($text)
    $BtnCopy.Content = "✓  Copied!"
    $BtnCopy.Foreground = $bc.ConvertFromString("#00FF87")
    $timer = [System.Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [TimeSpan]::FromSeconds(2)
    $timer.Add_Tick({ $BtnCopy.Content = "Copy to Clipboard"; $BtnCopy.Foreground = $bc.ConvertFromString("#555555"); $timer.Stop() })
    $timer.Start()
})

$Window.ShowDialog() | Out-Null
