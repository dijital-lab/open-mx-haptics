# Open MX Haptics: the settings window over mx-haptic.exe.
# -SelfTest builds the window, reads the device once, prints what it shows and exits.
param([switch]$SelfTest)

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
Add-Type -Namespace OpenMxHaptics -Name Dwm -MemberDefinition @'
[DllImport("dwmapi.dll")]
public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int value, int size);
[DllImport("shell32.dll", CharSet = CharSet.Unicode)]
public static extern int SetCurrentProcessExplicitAppUserModelID(string id);
'@
# Its own identity, so the taskbar shows this window's icon and not PowerShell's.
[void][OpenMxHaptics.Dwm]::SetCurrentProcessExplicitAppUserModelID('dijital-lab.OpenMXHaptics')

# A copy unpacked from a download carries the "came from the internet" mark on
# every file. Running it is the decision to trust it; without the mark Windows
# does not ask again each time a hook starts the program.
Get-ChildItem $PSScriptRoot -File -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue

$exe = @(
  (Join-Path $PSScriptRoot 'mx-haptic.exe'),
  (Join-Path $PSScriptRoot '..\target\release\mx-haptic.exe')
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $exe) { throw 'mx-haptic.exe was not found next to this script.' }
$presetsPath = [IO.Path]::ChangeExtension($exe, 'presets.json')
$defaultPresets = @{ done = 'completed'; attention = 'knock,knock' }
$defaultAppPattern = 'happy_alert'
$notifyPath = [IO.Path]::ChangeExtension($exe, 'notify.json')
$watchScript = Join-Path $PSScriptRoot 'notify-watch.ps1'
$watchShortcut = Join-Path ([Environment]::GetFolderPath('Startup')) 'Open MX Haptics notifications.lnk'

# Colours and radii follow OpenLogi's dark theme (themes/openlogi.json).
[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Open MX Haptics" SizeToContent="WidthAndHeight" ResizeMode="CanMinimize"
        WindowStartupLocation="CenterScreen" Background="#0A0A0A" Foreground="#F5F5F5"
        FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="14" UseLayoutRounding="True"
        TextOptions.TextFormattingMode="Display">
  <Window.Resources>
    <SolidColorBrush x:Key="Page" Color="#0A0A0A"/>
    <SolidColorBrush x:Key="Card" Color="#121212"/>
    <SolidColorBrush x:Key="Line" Color="#232323"/>
    <SolidColorBrush x:Key="Control" Color="#1C1C1C"/>
    <SolidColorBrush x:Key="ControlHover" Color="#262626"/>
    <SolidColorBrush x:Key="ControlActive" Color="#2E2E2E"/>
    <SolidColorBrush x:Key="ControlLine" Color="#2A2A2A"/>
    <SolidColorBrush x:Key="Text" Color="#F5F5F5"/>
    <SolidColorBrush x:Key="Muted" Color="#8F8F8F"/>
    <SolidColorBrush x:Key="Primary" Color="#2563EB"/>
    <SolidColorBrush x:Key="Ring" Color="#3B82F6"/>
    <SolidColorBrush x:Key="SwitchOff" Color="#333333"/>
    <SolidColorBrush x:Key="Warning" Color="#EAB308"/>
    <SolidColorBrush x:Key="Success" Color="#22C55E"/>

    <Style x:Key="StagePanel" TargetType="Border">
      <Setter Property="Background" Value="{StaticResource Card}"/>
      <Setter Property="BorderBrush" Value="{StaticResource Line}"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="12"/>
      <Setter Property="Padding" Value="20,18,20,16"/>
    </Style>
    <Style x:Key="Section" TargetType="TextBlock">
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Margin" Value="2,28,0,0"/>
    </Style>
    <Style x:Key="Subheading" TargetType="TextBlock">
      <Setter Property="FontWeight" Value="SemiBold"/>
    </Style>
    <Style x:Key="Caption" TargetType="TextBlock">
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Foreground" Value="{StaticResource Muted}"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
    </Style>

    <Style TargetType="Button">
      <Setter Property="Foreground" Value="{StaticResource Text}"/>
      <Setter Property="Background" Value="{StaticResource Control}"/>
      <Setter Property="BorderBrush" Value="{StaticResource ControlLine}"/>
      <Setter Property="Padding" Value="12,0"/>
      <Setter Property="Height" Value="32"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Face" Background="{TemplateBinding Background}"
                    BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" CornerRadius="6"
                    Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Face" Property="Background" Value="{StaticResource ControlHover}"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="Face" Property="Background" Value="{StaticResource ControlActive}"/>
              </Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True">
                <Setter TargetName="Face" Property="BorderBrush" Value="{StaticResource Ring}"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter Property="Opacity" Value="0.4"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Tile" TargetType="Button">
      <Setter Property="Foreground" Value="{StaticResource Text}"/>
      <Setter Property="Height" Value="70"/>
      <Setter Property="Margin" Value="0,0,8,8"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Face" Background="Transparent" BorderBrush="#1C1C1C" BorderThickness="1"
                    CornerRadius="8" Padding="11,10,8,8">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Face" Property="Background" Value="#141414"/>
                <Setter TargetName="Face" Property="BorderBrush" Value="{StaticResource ControlLine}"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="Face" Property="Background" Value="{StaticResource Control}"/>
              </Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True">
                <Setter TargetName="Face" Property="BorderBrush" Value="{StaticResource Ring}"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter Property="Opacity" Value="0.4"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Quiet" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="BorderBrush" Value="Transparent"/>
      <Setter Property="Foreground" Value="{StaticResource Muted}"/>
      <Setter Property="Height" Value="26"/>
      <Setter Property="Padding" Value="8,0"/>
      <Setter Property="FontSize" Value="12"/>
    </Style>

    <Style x:Key="Switch" TargetType="CheckBox">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <Border x:Name="Rail" Width="38" Height="22" CornerRadius="11"
                    Background="{StaticResource SwitchOff}" BorderThickness="1" BorderBrush="Transparent">
              <Ellipse x:Name="Knob" Width="16" Height="16" Fill="#FAFAFA" HorizontalAlignment="Left"
                       Margin="2,0"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="Rail" Property="Background" Value="{StaticResource Primary}"/>
                <Setter TargetName="Knob" Property="HorizontalAlignment" Value="Right"/>
              </Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True">
                <Setter TargetName="Rail" Property="BorderBrush" Value="{StaticResource Ring}"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter Property="Opacity" Value="0.35"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="SliderSide" TargetType="RepeatButton">
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="IsTabStop" Value="False"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RepeatButton">
            <Border Background="Transparent" Height="20">
              <Border Background="{TemplateBinding Background}" Height="4" CornerRadius="2"/>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="Slider">
      <Setter Property="IsMoveToPointEnabled" Value="True"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Slider">
            <Track x:Name="PART_Track" Height="20">
              <Track.DecreaseRepeatButton>
                <RepeatButton Command="Slider.DecreaseLarge" Style="{StaticResource SliderSide}"
                              Background="#D4D4D4"/>
              </Track.DecreaseRepeatButton>
              <Track.IncreaseRepeatButton>
                <RepeatButton Command="Slider.IncreaseLarge" Style="{StaticResource SliderSide}"
                              Background="{StaticResource SwitchOff}"/>
              </Track.IncreaseRepeatButton>
              <Track.Thumb>
                <Thumb Cursor="Hand">
                  <Thumb.Template>
                    <ControlTemplate TargetType="Thumb">
                      <Ellipse Width="16" Height="16" Fill="#FAFAFA" Stroke="#0A0A0A" StrokeThickness="1"/>
                    </ControlTemplate>
                  </Thumb.Template>
                </Thumb>
              </Track.Thumb>
            </Track>
            <ControlTemplate.Triggers>
              <Trigger Property="IsEnabled" Value="False">
                <Setter Property="Opacity" Value="0.35"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="10"/>
      <Setter Property="MinWidth" Value="10"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ScrollBar">
            <Border Background="Transparent">
              <Track x:Name="PART_Track" IsDirectionReversed="True">
                <Track.Thumb>
                  <Thumb>
                    <Thumb.Template>
                      <ControlTemplate TargetType="Thumb">
                        <Border Background="#333333" CornerRadius="3" Margin="2,2,3,2"/>
                      </ControlTemplate>
                    </Thumb.Template>
                  </Thumb>
                </Track.Thumb>
              </Track>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="ComboBoxItem">
      <Setter Property="Foreground" Value="{StaticResource Text}"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBoxItem">
            <Border x:Name="Row" Background="Transparent" CornerRadius="4" Padding="9,5">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsHighlighted" Value="True">
                <Setter TargetName="Row" Property="Background" Value="{StaticResource ControlHover}"/>
              </Trigger>
              <Trigger Property="IsSelected" Value="True">
                <Setter Property="Foreground" Value="#93C5FD"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ComboBox">
      <Setter Property="Foreground" Value="{StaticResource Text}"/>
      <Setter Property="Height" Value="32"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBox">
            <Grid>
              <ToggleButton Focusable="False" ClickMode="Press"
                            IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}">
                <ToggleButton.Template>
                  <ControlTemplate TargetType="ToggleButton">
                    <Border x:Name="Face" Background="{StaticResource Control}"
                            BorderBrush="{StaticResource ControlLine}" BorderThickness="1" CornerRadius="6">
                      <Path HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,1,11,0"
                            Data="M0,0 L4,4 L8,0" Stroke="{StaticResource Muted}" StrokeThickness="1.5"/>
                    </Border>
                    <ControlTemplate.Triggers>
                      <Trigger Property="IsMouseOver" Value="True">
                        <Setter TargetName="Face" Property="Background" Value="{StaticResource ControlHover}"/>
                      </Trigger>
                      <Trigger Property="IsChecked" Value="True">
                        <Setter TargetName="Face" Property="BorderBrush" Value="{StaticResource Ring}"/>
                      </Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </ToggleButton.Template>
              </ToggleButton>
              <ContentPresenter IsHitTestVisible="False" Margin="11,0,28,0" VerticalAlignment="Center"
                                Content="{TemplateBinding SelectionBoxItem}"/>
              <Popup x:Name="PART_Popup" Placement="Bottom" AllowsTransparency="True" Focusable="False"
                     PopupAnimation="Fade" IsOpen="{TemplateBinding IsDropDownOpen}">
                <Border Background="#171717" BorderBrush="{StaticResource ControlLine}" BorderThickness="1"
                        CornerRadius="6" Padding="4" Margin="0,4,0,0"
                        MinWidth="{TemplateBinding ActualWidth}">
                  <StackPanel IsItemsHost="True"/>
                </Border>
              </Popup>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsEnabled" Value="False">
                <Setter Property="Opacity" Value="0.4"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <ScrollViewer VerticalScrollBarVisibility="Auto" Focusable="False">
  <StackPanel Margin="28,22,28,14">
    <DockPanel Margin="2,0,0,18">
      <Button x:Name="RefreshButton" DockPanel.Dock="Right" Content="Refresh" VerticalAlignment="Center"/>
      <Image x:Name="LogoImage" DockPanel.Dock="Left" Width="52" Height="52" Margin="-2,0,14,0"
             VerticalAlignment="Center" RenderOptions.BitmapScalingMode="HighQuality" Visibility="Collapsed"/>
      <StackPanel VerticalAlignment="Center">
        <TextBlock x:Name="DeviceText" FontFamily="Segoe UI Variable Display, Segoe UI" FontSize="26"
                   FontWeight="SemiBold" Text="Looking for a mouse"/>
        <StackPanel Orientation="Horizontal" Margin="0,3,0,0">
          <Ellipse x:Name="StatusDot" Width="8" Height="8" Fill="{StaticResource Muted}"
                   VerticalAlignment="Center" Margin="0,1,7,0"/>
          <TextBlock x:Name="RouteText" Style="{StaticResource Caption}"/>
        </StackPanel>
      </StackPanel>
    </DockPanel>

    <Grid>
    <Grid.ColumnDefinitions>
      <ColumnDefinition Width="512"/><ColumnDefinition Width="40"/><ColumnDefinition Width="512"/>
    </Grid.ColumnDefinitions>
    <StackPanel Grid.Column="0">
    <Border Style="{StaticResource StagePanel}">
      <StackPanel>
        <DockPanel>
          <CheckBox x:Name="EnabledBox" Style="{StaticResource Switch}" DockPanel.Dock="Right"/>
          <TextBlock Style="{StaticResource Subheading}" Text="Haptic feedback" VerticalAlignment="Center"/>
        </DockPanel>
        <Canvas x:Name="Stage" Height="104" Width="470" Margin="0,18,0,6" HorizontalAlignment="Center"/>
        <TextBlock x:Name="StageLabel" Style="{StaticResource Caption}" HorizontalAlignment="Center"/>
        <Border Height="1" Background="{StaticResource Line}" Margin="0,16,0,14"/>
        <DockPanel>
          <TextBlock Text="Intensity" Width="76" VerticalAlignment="Center"/>
          <Button x:Name="DefaultButton" Style="{StaticResource Quiet}" DockPanel.Dock="Right"
                  Content="Reset" Margin="6,0,-8,0"/>
          <TextBlock x:Name="IntensityText" DockPanel.Dock="Right" Width="50" TextAlignment="Right"
                     VerticalAlignment="Center" Text="-"/>
          <Slider x:Name="IntensitySlider" Minimum="0" Maximum="100" SmallChange="5" LargeChange="10"
                  TickFrequency="5" IsSnapToTickEnabled="True" VerticalAlignment="Center"/>
        </DockPanel>
      </StackPanel>
    </Border>

    <TextBlock Style="{StaticResource Section}" Text="Feel a waveform"/>
    <UniformGrid x:Name="WaveformPanel" Columns="4" Margin="0,12,-8,-8"/>
    </StackPanel>

    <StackPanel Grid.Column="2">
    <TextBlock Style="{StaticResource Section}" Margin="2,0,0,0" Text="Notify me"/>
    <Grid Margin="2,12,0,0">
      <Grid.ColumnDefinitions>
        <ColumnDefinition Width="158"/><ColumnDefinition Width="*"/>
        <ColumnDefinition Width="70"/><ColumnDefinition Width="56"/>
      </Grid.ColumnDefinitions>
      <Grid.RowDefinitions><RowDefinition/><RowDefinition/></Grid.RowDefinitions>
      <TextBlock Grid.Row="0" Text="When a turn finishes" VerticalAlignment="Center" Margin="0,0,0,8"/>
      <ComboBox x:Name="DoneWave" Grid.Row="0" Grid.Column="1" Margin="0,0,8,8"/>
      <ComboBox x:Name="DoneCount" Grid.Row="0" Grid.Column="2" Margin="0,0,8,8"/>
      <Button x:Name="DoneTest" Grid.Row="0" Grid.Column="3" Content="Test" Margin="0,0,0,8"/>
      <TextBlock Grid.Row="1" Text="When an agent waits" VerticalAlignment="Center"/>
      <ComboBox x:Name="AttentionWave" Grid.Row="1" Grid.Column="1" Margin="0,0,8,0"/>
      <ComboBox x:Name="AttentionCount" Grid.Row="1" Grid.Column="2" Margin="0,0,8,0"/>
      <Button x:Name="AttentionTest" Grid.Row="1" Grid.Column="3" Content="Test"/>
    </Grid>

    <TextBlock Style="{StaticResource Section}" Text="Send from"/>
    <StackPanel x:Name="AgentPanel" Margin="2,4,0,0"/>

    <TextBlock Style="{StaticResource Section}" Text="Listen to apps"/>
    <TextBlock x:Name="NotifyCaption" Style="{StaticResource Caption}" Margin="2,6,0,0"
               Text="For apps that have no hooks. The mouse plays the pattern you pick when a chosen app shows a Windows notification. Only the app's name is read, never the message."/>
    <StackPanel x:Name="NotifyPanel" Margin="2,4,0,0"/>
    </StackPanel>
    </Grid>

    <DockPanel Margin="2,18,0,0">
      <TextBlock x:Name="SignatureText" DockPanel.Dock="Right" Style="{StaticResource Caption}"
                 Foreground="#5C5C5C" Margin="16,0,0,0" VerticalAlignment="Bottom"/>
      <TextBlock x:Name="MessageText" Style="{StaticResource Caption}" Foreground="{StaticResource Warning}"
                 MinHeight="18"/>
    </DockPanel>
  </StackPanel>
  </ScrollViewer>
</Window>
'@

$window = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
$iconPath = @(
  (Join-Path $PSScriptRoot 'open-mx-haptics.ico'),
  (Join-Path $PSScriptRoot '..\assets\open-mx-haptics.ico')
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($iconPath) {
  # Read in full and let go, so a later install can replace the file while the window is open.
  $iconStream = [IO.File]::OpenRead((Resolve-Path $iconPath).Path)
  $window.Icon = [Windows.Media.Imaging.BitmapFrame]::Create($iconStream, 'None', 'OnLoad')
  $iconStream.Close()
}
$ui = @{}
foreach ($node in $xaml.SelectNodes('//*[@*[local-name()="Name"]]')) {
  $name = $node.GetAttribute('Name', 'http://schemas.microsoft.com/winfx/2006/xaml')
  if ($name -and -not $name.StartsWith('PART_')) {
    $found = $window.FindName($name)
    if ($found) { $ui[$name] = $found }
  }
}

if ($window.Icon) {
  # The largest drawing in the icon file, beside the name of the mouse.
  $ui.LogoImage.Source = $window.Icon.Decoder.Frames | Sort-Object PixelWidth -Descending | Select-Object -First 1
  $ui.LogoImage.Visibility = 'Visible'
}

$version = (& $exe --version 2>$null | Select-Object -First 1)
$ui.SignatureText.Text = if ($version -match '^\d+\.\d+') { "Open MX Haptics $version, by dijital lab" }
else { 'Open MX Haptics, by dijital lab' }

$script:loading = $false
$script:state = $null
$script:playing = $false

# How each waveform is drawn: 24 steps of strength, 0 to 9. Read from the
# names and from how they feel, not measured on the motor.
$shapes = @{
  sharp_state_change = '000000000009300000000000'
  damp_state_change  = '000000001357753100000000'
  sharp_collision    = '000000009642100000000000'
  damp_collision     = '000000014676432110000000'
  subtle_collision   = '000000000134310000000000'
  happy_alert        = '003100000620000009400000'
  angry_alert        = '008888000088880000000000'
  completed          = '002100021000008985200000'
  square             = '077770000777700007777000'
  wave               = '013575310135753101357531'
  firework           = '011223345900000937152310'
  mad                = '839572946183759264817350'
  knock              = '000009200000092000000000'
  jingle             = '040608040608040900000000'
  ringing            = '909080807070606050504030'
  whisper_collision  = '000000000012100000000000'
}
$unknownShape = '000000000565000000000000'

function Get-Samples([string]$pattern, [int]$count) {
  $parts = @($pattern.Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
  if ($parts.Count -eq 0) { return ,(@(0.0) * $count) }
  $samples = New-Object 'System.Collections.Generic.List[double]'
  $each = [Math]::Floor($count / $parts.Count)
  foreach ($part in $parts) {
    $shape = if ($shapes.ContainsKey($part)) { $shapes[$part] } else { $unknownShape }
    for ($i = 0; $i -lt $each; $i++) {
      $samples.Add(([int][string]$shape[[Math]::Floor($i * 24 / $each)]) / 9.0)
    }
  }
  while ($samples.Count -lt $count) { $samples.Add(0.0) }
  ,$samples.ToArray()
}

function New-Bars($canvas, [int]$count, [double]$width, [double]$pitch) {
  $bars = @()
  for ($i = 0; $i -lt $count; $i++) {
    $bar = New-Object Windows.Shapes.Rectangle
    $bar.Width = $width
    $bar.RadiusX = $width / 2
    $bar.RadiusY = $width / 2
    [Windows.Controls.Canvas]::SetLeft($bar, $i * $pitch)
    [void]$canvas.Children.Add($bar)
    $bars += $bar
  }
  ,$bars
}

function Set-BarHeights($bars, $samples, [double]$room, [double]$scale) {
  for ($i = 0; $i -lt $bars.Count; $i++) {
    $height = [Math]::Max($bars[$i].Width, $samples[$i] * $scale * $room)
    $bars[$i].Height = $height
    [Windows.Controls.Canvas]::SetTop($bars[$i], ($room - $height) / 2)
  }
}

# The stage: the pattern last shown, drawn at the current intensity. Bars past
# $script:lit wait for the sweep that follows a play.
$stageBars = New-Bars $ui.Stage 59 5 8
$script:stageSamples = Get-Samples '' 59
$script:lit = 59
$restBrush = New-Object Windows.Media.SolidColorBrush ([Windows.Media.Color]::FromRgb(0x2A, 0x2A, 0x2A))
$offBrush = New-Object Windows.Media.SolidColorBrush ([Windows.Media.Color]::FromRgb(0x3D, 0x3D, 0x3D))
$strengthBrushes = 0..9 | ForEach-Object {
  # OpenLogi's chart blues, from the accent up to the lightest.
  $t = $_ / 9.0
  New-Object Windows.Media.SolidColorBrush ([Windows.Media.Color]::FromRgb(
      [byte](0x25 + (0x93 - 0x25) * $t), [byte](0x63 + (0xC5 - 0x63) * $t), [byte](0xEB + (0xFD - 0xEB) * $t)))
}

function Update-Stage {
  $on = [bool]$ui.EnabledBox.IsChecked
  $scale = if ($on) { [Math]::Max(0.06, $ui.IntensitySlider.Value / 100) } else { 0.5 }
  Set-BarHeights $stageBars $script:stageSamples 104 $scale
  for ($i = 0; $i -lt $stageBars.Count; $i++) {
    $sample = $script:stageSamples[$i]
    $stageBars[$i].Fill = if ($sample -le 0 -or $i -ge $script:lit) { $restBrush }
    elseif (-not $on) { $offBrush }
    else { $strengthBrushes[[int][Math]::Round($sample * 9)] }
  }
}

function Format-Pattern([string]$pattern) {
  $parts = @($pattern.Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
  if ($parts.Count -eq 0) { return '' }
  $same = @($parts | Select-Object -Unique).Count -eq 1
  if ($same -and $parts.Count -eq 2) { return "$(Format-Wave $parts[0]), twice" }
  if ($same -and $parts.Count -eq 3) { return "$(Format-Wave $parts[0]), three times" }
  ($parts | ForEach-Object { Format-Wave $_ }) -join ', '
}

function Show-Pattern([string]$pattern, [switch]$Sweep) {
  if (-not $pattern) { return }
  $script:stageSamples = Get-Samples $pattern 59
  $ui.StageLabel.Text = Format-Pattern $pattern
  $script:lit = if ($Sweep) { 0 } else { 59 }
  Update-Stage
  if ($Sweep) { $sweepTimer.Start() }
}

$sweepTimer = New-Object Windows.Threading.DispatcherTimer
$sweepTimer.Interval = [TimeSpan]::FromMilliseconds(14)
$sweepTimer.Add_Tick({
  $script:lit = [Math]::Min(59, $script:lit + 2)
  Update-Stage
  if ($script:lit -ge 59) { $sweepTimer.Stop() }
})

# A play runs beside the window, so the sweep is not held up by it.
$playTimer = New-Object Windows.Threading.DispatcherTimer
$playTimer.Interval = [TimeSpan]::FromMilliseconds(30)
$playTimer.Add_Tick({
  if (-not $script:process.HasExited) { return }
  $playTimer.Stop()
  $script:playing = $false
  $text = $script:process.StandardError.ReadToEnd().Trim()
  if ($script:process.ExitCode -eq 0) { Show-Message '' }
  elseif ($script:state -and -not $script:state.enabled) {
    Show-Message 'Haptic feedback is off, so the mouse stays still.'
  }
  else { Show-Message $text }
})

function Invoke-Haptic {
  param([string[]]$Arguments)
  $output = & $exe @Arguments 2>&1
  $text = ($output | ForEach-Object { "$_" }) -join "`n"
  [pscustomobject]@{ Ok = ($LASTEXITCODE -eq 0); Text = $text }
}

function Read-Json($result) {
  ($result.Text -split "`n" | Where-Object { $_ -match '^\s*[\{\[]' } | Select-Object -Last 1) | ConvertFrom-Json
}

function Show-Message([string]$text) { $ui.MessageText.Text = ($text -replace '^mx-haptic: ', '') }
function Format-Wave([string]$id) { $id.Replace('_', ' ') }
function Get-WaveId([string]$label) { $label.Replace(' ', '_') }

function Set-DeviceControls([bool]$on) {
  foreach ($name in 'EnabledBox', 'IntensitySlider', 'DefaultButton', 'WaveformPanel',
    'DoneTest', 'AttentionTest') { $ui[$name].IsEnabled = $on }
}

function Read-Presets {
  $presets = $defaultPresets.Clone()
  if (Test-Path $presetsPath) {
    try {
      $saved = Get-Content $presetsPath -Raw | ConvertFrom-Json
      foreach ($key in 'done', 'attention') { if ($saved.$key) { $presets[$key] = [string]$saved.$key } }
    } catch { Show-Message 'Could not read the saved notifications; showing the defaults.' }
  }
  $presets
}

function Get-Pattern($waveBox, $countBox) {
  if (-not $waveBox.SelectedItem) { return $null }
  $count = [int]([string]$countBox.SelectedItem).TrimEnd('x')
  (@(Get-WaveId ([string]$waveBox.SelectedItem)) * $count) -join ','
}

function Save-Presets {
  if ($script:loading) { return }
  $done = Get-Pattern $ui.DoneWave $ui.DoneCount
  $attention = Get-Pattern $ui.AttentionWave $ui.AttentionCount
  if (-not $done -or -not $attention) { return }
  # ASCII: the helper reads plain JSON and a byte-order mark would break it.
  [ordered]@{ done = $done; attention = $attention } | ConvertTo-Json |
    Set-Content $presetsPath -Encoding ASCII
}

function Select-Pattern($waveBox, $countBox, [string]$pattern) {
  $parts = @($pattern.Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
  if ($parts.Count -eq 0) { return }
  $label = Format-Wave $parts[0]
  if ($waveBox.Items.Contains($label)) { $waveBox.SelectedItem = $label }
  $countBox.SelectedItem = "$([Math]::Min([Math]::Max($parts.Count, 1), 3))x"
}

function Update-FromStatus($result) {
  if (-not $result.Ok) {
    $script:state = $null
    $ui.DeviceText.Text = 'No haptic mouse found'
    $ui.RouteText.Text = 'Wake the mouse, then press Refresh.'
    $ui.StatusDot.Fill = $window.FindResource('Muted')
    Set-DeviceControls $false
    Show-Message $result.Text
    return
  }
  $state = Read-Json $result
  $script:state = $state
  $script:loading = $true
  try {
    $kind = ($state.route | Get-Member -MemberType NoteProperty | Select-Object -First 1).Name
    $where = $state.route.$kind
    $ui.DeviceText.Text = if ($state.name) { $state.name } else { 'Haptic mouse' }
    $ui.RouteText.Text = if ($where.slot) { "Connected through a $kind receiver, slot $($where.slot)" }
    else { 'Connected directly' }
    $ui.StatusDot.Fill = $window.FindResource('Success')
    $ui.EnabledBox.IsChecked = [bool]$state.enabled
    $ui.IntensitySlider.TickFrequency = if ($state.levels -eq 'quarters') { 25 } else { 5 }
    $ui.IntensitySlider.Value = [double]$state.intensity
    $ui.IntensityText.Text = "$($state.intensity) %"
    $ui.DefaultButton.ToolTip = "Back to the mouse's own $($state.default_intensity) %"
    Set-DeviceControls $true
    $ui.IntensitySlider.IsEnabled = ($state.levels -ne 'unknown')

    if ($ui.WaveformPanel.Children.Count -eq 0) {
      foreach ($id in $state.waveforms) {
        $glyph = New-Object Windows.Controls.Canvas
        $glyph.Height = 26
        $glyph.HorizontalAlignment = 'Left'
        $ink = New-Object Windows.Media.SolidColorBrush ([Windows.Media.Color]::FromRgb(0x6B, 0x6B, 0x6B))
        $bars = New-Bars $glyph 24 2.5 4
        Set-BarHeights $bars (Get-Samples ([string]$id) 24) 26 1
        foreach ($bar in $bars) { $bar.Fill = $ink }
        $label = New-Object Windows.Controls.TextBlock
        $label.Text = Format-Wave $id
        $label.FontSize = 12
        $label.Margin = '0,8,0,0'
        $label.TextTrimming = 'CharacterEllipsis'
        $content = New-Object Windows.Controls.StackPanel
        [void]$content.Children.Add($glyph)
        [void]$content.Children.Add($label)
        $button = New-Object Windows.Controls.Button
        $button.Style = $window.FindResource('Tile')
        $button.Content = $content
        $button.Tag = [string]$id
        $button.ToolTip = "Play $(Format-Wave $id)"
        $button.Add_Click({ param($sender) Invoke-Play ([string]$sender.Tag) })
        # The shape takes the accent while the pointer is on its tile.
        $button.Add_MouseEnter({ param($sender)
          $sender.Content.Children[0].Children[0].Fill.Color = [Windows.Media.Color]::FromRgb(0x60, 0xA5, 0xFA) })
        $button.Add_MouseLeave({ param($sender)
          $sender.Content.Children[0].Children[0].Fill.Color = [Windows.Media.Color]::FromRgb(0x6B, 0x6B, 0x6B) })
        [void]$ui.WaveformPanel.Children.Add($button)
      }
      foreach ($box in $ui.DoneWave, $ui.AttentionWave) {
        foreach ($id in $state.waveforms) { [void]$box.Items.Add((Format-Wave $id)) }
      }
      $presets = Read-Presets
      Select-Pattern $ui.DoneWave $ui.DoneCount $presets.done
      Select-Pattern $ui.AttentionWave $ui.AttentionCount $presets.attention
      Show-Pattern (Get-Pattern $ui.DoneWave $ui.DoneCount)
    }
  } finally { $script:loading = $false }
  Update-Stage
}

function Update-Agents($result) {
  if (-not $result.Ok) { Show-Message $result.Text }
  $agents = Read-Json $result
  if (-not $agents) { return }
  $ui.AgentPanel.Children.Clear()
  foreach ($agent in $agents) {
    $row = New-Object Windows.Controls.DockPanel
    $row.Margin = '0,10,0,0'
    $switch = New-Object Windows.Controls.CheckBox
    $switch.Style = $window.FindResource('Switch')
    $switch.IsChecked = [bool]$agent.enabled
    $switch.IsEnabled = [bool]$agent.installed -and -not $agent.problem
    $switch.Tag = [string]$agent.id
    $switch.Add_Click({
      param($sender)
      $action = if ($sender.IsChecked) { 'enable' } else { 'disable' }
      Show-Message ''
      Update-Agents (Invoke-Haptic @('agents', $action, [string]$sender.Tag))
    })
    [Windows.Controls.DockPanel]::SetDock($switch, 'Right')
    [void]$row.Children.Add($switch)

    $text = New-Object Windows.Controls.StackPanel
    $title = New-Object Windows.Controls.TextBlock
    $title.Text = $agent.name
    $caption = New-Object Windows.Controls.TextBlock
    $caption.Style = $window.FindResource('Caption')
    $caption.Margin = '0,1,0,0'
    $caption.Text = if ($agent.problem) { 'Its settings file could not be read, so it was left alone.' }
    elseif (-not $agent.installed) { 'Not found on this computer' }
    elseif ($agent.elsewhere) { 'Its hooks call another copy of this program. Switch it off and on to point them here.' }
    else { 'Hooks: ' + (($agent.events | ForEach-Object { $_.event }) -join ', ') }
    if (-not $agent.installed) { $title.Foreground = $window.FindResource('Muted') }
    if ($agent.elsewhere) { $caption.Foreground = $window.FindResource('Warning') }
    [void]$text.Children.Add($title)
    [void]$text.Children.Add($caption)
    [void]$row.Children.Add($text)
    [void]$ui.AgentPanel.Children.Add($row)
  }
}

# Apps that have a notification in the notification centre right now, as
# id -> name. Only who sent each one is read. $null when Windows refuses.
function Get-ToastApps {
  $found = [ordered]@{}
  try {
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $null = [Windows.UI.Notifications.Management.UserNotificationListener, Windows.UI.Notifications, ContentType = WindowsRuntime]
    $null = [Windows.UI.Notifications.NotificationKinds, Windows.UI.Notifications, ContentType = WindowsRuntime]
    $listener = [Windows.UI.Notifications.Management.UserNotificationListener]::Current
    if ("$($listener.GetAccessStatus())" -ne 'Allowed') { return $null }
    $asTask = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
      $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and
      $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
    } | Select-Object -First 1
    $listType = [System.Collections.Generic.IReadOnlyList[Windows.UI.Notifications.UserNotification]]
    $operation = $listener.GetNotificationsAsync([Windows.UI.Notifications.NotificationKinds]::Toast)
    $task = $asTask.MakeGenericMethod($listType).Invoke($null, @($operation))
    if (-not $task.Wait(4000)) { return $null }
    foreach ($toast in $task.Result) {
      try {
        $id = [string]$toast.AppInfo.AppUserModelId
        if ($id -and -not $found.Contains($id)) { $found[$id] = [string]$toast.AppInfo.DisplayInfo.DisplayName }
      } catch { }
    }
  } catch { return $null }
  $found
}

function Read-NotifyApps {
  $apps = [ordered]@{}
  if (Test-Path $notifyPath) {
    try {
      $saved = [IO.File]::ReadAllText($notifyPath) | ConvertFrom-Json
      foreach ($app in @($saved.apps)) {
        if (-not $app.id) { continue }
        $pattern = if ($app.pattern) { [string]$app.pattern } else { $defaultAppPattern }
        $apps[[string]$app.id] = @{ name = [string]$app.name; pattern = $pattern; on = ($app.on -ne $false) }
      }
    } catch { Show-Message 'Could not read the list of apps to listen to.' }
  }
  $apps
}

function Test-Watcher {
  $held = $null
  if ([Threading.Mutex]::TryOpenExisting('OpenMXHapticsNotifyWatch', [ref]$held)) { $held.Dispose(); return $true }
  $false
}

# The watcher runs, and starts at sign-in, only while an app is switched on.
function Sync-Watcher($apps) {
  if ($apps.Count -eq 0) {
    # Only this copy's own shortcut: a second copy of the program, such as a
    # fresh build, must not switch off the watcher of the installed one.
    if (Test-Path $watchShortcut) {
      $existing = (New-Object -ComObject WScript.Shell).CreateShortcut($watchShortcut)
      if ($existing.Arguments -like "*$watchScript*") { Remove-Item $watchShortcut -ErrorAction SilentlyContinue }
    }
    return
  }
  if (-not (Test-Path $watchScript)) { Show-Message 'notify-watch.ps1 is missing, so no app is listened to.'; return }
  $arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$watchScript`" -Exe `"$exe`""
  $link = (New-Object -ComObject WScript.Shell).CreateShortcut($watchShortcut)
  $link.TargetPath = 'powershell.exe'
  $link.Arguments = $arguments
  $link.WindowStyle = 7
  $link.Description = 'Open MX Haptics: listens for app notifications'
  $link.Save()
  if (-not (Test-Watcher)) { Start-Process powershell.exe -ArgumentList $arguments -WindowStyle Hidden }
}

function Get-OnApps($apps) {
  $on = [ordered]@{}
  foreach ($id in $apps.Keys) { if ($apps[$id].on) { $on[$id] = $apps[$id] } }
  $on
}

function Save-NotifyApps($apps) {
  # An app left off with the starting pattern is not worth remembering.
  $list = @($apps.Keys | Where-Object { $apps[$_].on -or $apps[$_].pattern -ne $defaultAppPattern } |
      ForEach-Object { [ordered]@{ id = $_; name = $apps[$_].name; pattern = $apps[$_].pattern; on = [bool]$apps[$_].on } })
  # Written without a byte-order mark.
  [IO.File]::WriteAllText($notifyPath, ([ordered]@{ apps = $list } | ConvertTo-Json -Depth 4))
  Sync-Watcher (Get-OnApps $apps)
}

# Stores one row of the list as it now stands and returns its pattern.
function Save-AppRow($parts) {
  $apps = Read-NotifyApps
  $pattern = if ($parts.wave) { Get-Pattern $parts.wave $parts.count } else { $null }
  if (-not $pattern) {
    $pattern = if ($apps.Contains($parts.id)) { $apps[$parts.id].pattern } else { $defaultAppPattern }
  }
  $on = [bool]$parts.switch.IsChecked
  $apps[$parts.id] = @{ name = $parts.name; pattern = $pattern; on = $on }
  foreach ($part in $parts.title, $parts.wave, $parts.count) {
    if ($part) { $part.Opacity = if ($on) { 1 } else { 0.5 } }
  }
  Show-Message ''
  Save-NotifyApps $apps
  $pattern
}

function Update-NotifyApps {
  $saved = Read-NotifyApps
  $seen = Get-ToastApps
  $ui.NotifyPanel.Children.Clear()
  $rows = [ordered]@{}
  foreach ($id in $saved.Keys) { $rows[$id] = $saved[$id].name }
  if ($seen) { foreach ($id in $seen.Keys) { if (-not $rows.Contains($id)) { $rows[$id] = $seen[$id] } } }

  $note = if ($null -eq $seen) { 'Windows did not let this window see notifications, so nothing can be listened to.' }
  elseif ($rows.Count -eq 0) { 'No app has a notification waiting. Let the app notify you once, then press Refresh.' }
  else { '' }
  if ($note) {
    $line = New-Object Windows.Controls.TextBlock
    $line.Style = $window.FindResource('Caption')
    $line.Margin = '0,8,0,0'
    $line.Text = $note
    [void]$ui.NotifyPanel.Children.Add($line)
  }
  $waveforms = if ($script:state) { @($script:state.waveforms) } else { @() }
  $wasLoading = $script:loading
  $script:loading = $true
  try {
    foreach ($id in $rows.Keys) {
      $entry = if ($saved.Contains($id)) { $saved[$id] }
      else { @{ name = $rows[$id]; pattern = $defaultAppPattern; on = $false } }
      $dim = if ($entry.on) { 1 } else { 0.5 }

      # The same columns as "Notify me", so the two lists line up.
      $row = New-Object Windows.Controls.Grid
      $row.Margin = '0,8,0,0'
      foreach ($width in 158, -1, 70, 56) {
        $column = New-Object Windows.Controls.ColumnDefinition
        $column.Width = if ($width -lt 0) { New-Object Windows.GridLength 1, 'Star' }
        else { New-Object Windows.GridLength $width }
        $row.ColumnDefinitions.Add($column)
      }
      $parts = @{ id = $id; name = $rows[$id] }

      $title = New-Object Windows.Controls.TextBlock
      $title.Text = if ($rows[$id]) { $rows[$id] } else { $id }
      $title.ToolTip = $title.Text
      $title.VerticalAlignment = 'Center'
      $title.Margin = '0,0,8,0'
      $title.TextTrimming = 'CharacterEllipsis'
      $title.Opacity = $dim
      $parts.title = $title
      [void]$row.Children.Add($title)

      $switch = New-Object Windows.Controls.CheckBox
      $switch.Style = $window.FindResource('Switch')
      $switch.HorizontalAlignment = 'Right'
      $switch.IsChecked = [bool]$entry.on
      $switch.IsEnabled = ($null -ne $seen)
      $switch.Tag = $parts
      $switch.Add_Click({ param($sender) [void](Save-AppRow $sender.Tag) })
      [Windows.Controls.Grid]::SetColumn($switch, 3)
      $parts.switch = $switch
      [void]$row.Children.Add($switch)

      # Every app carries its own pattern, so each one can be told apart.
      if ($waveforms.Count -gt 0) {
        $waveBox = New-Object Windows.Controls.ComboBox
        foreach ($wave in $waveforms) { [void]$waveBox.Items.Add((Format-Wave $wave)) }
        $countBox = New-Object Windows.Controls.ComboBox
        foreach ($count in '1x', '2x', '3x') { [void]$countBox.Items.Add($count) }
        $countBox.SelectedItem = '1x'
        Select-Pattern $waveBox $countBox $entry.pattern
        $parts.wave = $waveBox
        $parts.count = $countBox
        $column = 1
        foreach ($box in $waveBox, $countBox) {
          $box.Margin = '0,0,8,0'
          $box.Opacity = $dim
          $box.Tag = $parts
          $box.Add_SelectionChanged({
            param($sender)
            if ($script:loading) { return }
            # Played at once: that is how you feel which one you picked.
            Invoke-Play (Save-AppRow $sender.Tag)
          })
          [Windows.Controls.Grid]::SetColumn($box, $column)
          $column++
          [void]$row.Children.Add($box)
        }
      }
      [void]$ui.NotifyPanel.Children.Add($row)
    }
  } finally { $script:loading = $wasLoading }
  # Brings the watcher back after a sign-out, an update or a crash.
  if ($null -ne $seen) { Sync-Watcher (Get-OnApps $saved) }
}

function Update-State {
  Show-Message ''
  $status = Invoke-Haptic @('--status')
  # A mouse that had dozed off can miss the first look; the second finds it.
  if (-not $status.Ok) { $status = Invoke-Haptic @('--status') }
  Update-FromStatus $status
  Update-Agents (Invoke-Haptic @('agents'))
  Update-NotifyApps
}

function Invoke-Play([string]$pattern) {
  if (-not $pattern -or $script:playing) { return }
  $start = New-Object Diagnostics.ProcessStartInfo $exe, $pattern
  $start.UseShellExecute = $false
  $start.CreateNoWindow = $true
  $start.RedirectStandardError = $true
  $script:process = [Diagnostics.Process]::Start($start)
  $script:playing = $true
  Show-Pattern $pattern -Sweep
  $playTimer.Start()
}

foreach ($box in $ui.DoneCount, $ui.AttentionCount) {
  foreach ($count in '1x', '2x', '3x') { [void]$box.Items.Add($count) }
  $box.SelectedItem = '1x'
}

# The slider writes once it has rested, so a drag sends one request, not fifty.
$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(350)
$timer.Add_Tick({
  $timer.Stop()
  $percent = [int]$ui.IntensitySlider.Value
  Show-Message ''
  # Square is what Logi Options+ previews a new strength with.
  $arguments = @('--intensity', "$percent")
  if ($ui.EnabledBox.IsChecked) { $arguments += 'square'; Show-Pattern 'square' -Sweep }
  Update-FromStatus (Invoke-Haptic $arguments)
})
$ui.IntensitySlider.Add_ValueChanged({
  $ui.IntensityText.Text = "$([int]$ui.IntensitySlider.Value) %"
  Update-Stage
  if (-not $script:loading) { $timer.Stop(); $timer.Start() }
})
$ui.EnabledBox.Add_Click({
  $switch = if ($ui.EnabledBox.IsChecked) { @('--on', 'damp_state_change') } else { @('--off') }
  Show-Message ''
  Update-FromStatus (Invoke-Haptic $switch)
})
$ui.DefaultButton.Add_Click({
  if ($script:state) { $ui.IntensitySlider.Value = [double]$script:state.default_intensity }
})
$ui.RefreshButton.Add_Click({ Update-State })
$ui.DoneTest.Add_Click({ Invoke-Play (Get-Pattern $ui.DoneWave $ui.DoneCount) })
$ui.AttentionTest.Add_Click({ Invoke-Play (Get-Pattern $ui.AttentionWave $ui.AttentionCount) })
foreach ($pair in @($ui.DoneWave, $ui.DoneCount), @($ui.AttentionWave, $ui.AttentionCount)) {
  foreach ($box in $pair) {
    $box.Tag = $pair
    $box.Add_SelectionChanged({ param($sender)
      Save-Presets
      if (-not $script:loading) { Show-Pattern (Get-Pattern $sender.Tag[0] $sender.Tag[1]) }
    })
  }
}

Set-DeviceControls $false
Update-State

if ($SelfTest) {
  [pscustomobject]@{
    Device    = $ui.DeviceText.Text
    Route     = $ui.RouteText.Text
    Enabled   = $ui.EnabledBox.IsChecked
    Intensity = $ui.IntensityText.Text
    Stage     = $ui.StageLabel.Text
    Waveforms = $ui.WaveformPanel.Children.Count
    Done      = Get-Pattern $ui.DoneWave $ui.DoneCount
    Attention = Get-Pattern $ui.AttentionWave $ui.AttentionCount
    Apps      = $ui.NotifyPanel.Children.Count
    Listening = ((Get-OnApps (Read-NotifyApps)).Values | ForEach-Object { "$($_.name)=$($_.pattern)" }) -join '; '
    Agents    = $ui.AgentPanel.Children.Count
    Message   = $ui.MessageText.Text
  } | Format-List
  exit 0
}

# An update replaces the watcher's script, and the watcher that was running
# ends by itself a moment later. Look once more after that moment, so the new
# one is started rather than found "already running" just before it stops.
$watchTimer = New-Object Windows.Threading.DispatcherTimer
$watchTimer.Interval = [TimeSpan]::FromSeconds(3)
$watchTimer.Add_Tick({
  $watchTimer.Stop()
  Sync-Watcher (Get-OnApps (Read-NotifyApps))
})
$watchTimer.Start()

$window.MaxHeight = [Windows.SystemParameters]::WorkArea.Height
$window.Add_SourceInitialized({
  # A dark title bar to go with the dark page (Windows 10 2004 and later).
  $handle = (New-Object Windows.Interop.WindowInteropHelper $window).Handle
  $dark = 1
  [void][OpenMxHaptics.Dwm]::DwmSetWindowAttribute($handle, 20, [ref]$dark, 4)
})
# Started from a hidden console, the window would open behind whatever has
# focus: raise it once.
$window.Add_ContentRendered({
  $window.Topmost = $true
  [void]$window.Activate()
  $window.Topmost = $false
})
[void]$window.ShowDialog()
