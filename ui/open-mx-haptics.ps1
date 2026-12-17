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

# The three questions the window opens with are asked at once, while the
# window itself is still being built, and read when their turn comes.
function Start-Helper([string]$arguments) {
  $start = New-Object Diagnostics.ProcessStartInfo $exe, $arguments
  $start.UseShellExecute = $false
  $start.CreateNoWindow = $true
  $start.RedirectStandardOutput = $true
  $start.RedirectStandardError = $true
  [Diagnostics.Process]::Start($start)
}
function Receive-Helper($process) {
  $text = $process.StandardOutput.ReadToEnd() + "`n" + $process.StandardError.ReadToEnd()
  $process.WaitForExit()
  $result = [pscustomobject]@{ Ok = ($process.ExitCode -eq 0); Text = $text.Trim() }
  $process.Dispose()
  $result
}
$script:early = @{
  version = Start-Helper '--version'; status = Start-Helper '--status'; agents = Start-Helper 'agents'
}
$presetsPath = [IO.Path]::ChangeExtension($exe, 'presets.json')
$script:toastJob = $null
$defaultPresets = @{ done = 'completed'; attention = 'knock,knock' }
$defaultAppPattern = 'happy_alert'
$notifyPath = [IO.Path]::ChangeExtension($exe, 'notify.json')
$windowPath = [IO.Path]::ChangeExtension($exe, 'window.json')
$watchExe = Join-Path (Split-Path $exe) 'mx-haptic-watch.exe'

# Colours and radii follow OpenLogi's dark theme (themes/openlogi.json).
[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Open MX Haptics" SizeToContent="WidthAndHeight" ResizeMode="CanMinimize"
        WindowStartupLocation="CenterScreen" Background="{DynamicResource Page}" Foreground="{DynamicResource Text}"
        FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="14" UseLayoutRounding="True"
        TextOptions.TextFormattingMode="Display">
  <Window.Resources>
    <SolidColorBrush x:Key="Page" Color="#0A0A0A"/>
    <SolidColorBrush x:Key="Card" Color="#121212"/>
    <SolidColorBrush x:Key="Line" Color="#232323"/>
    <SolidColorBrush x:Key="Rule" Color="#1A1A1A"/>
    <SolidColorBrush x:Key="Control" Color="#1C1C1C"/>
    <SolidColorBrush x:Key="ControlHover" Color="#262626"/>
    <SolidColorBrush x:Key="ControlActive" Color="#2E2E2E"/>
    <SolidColorBrush x:Key="ControlLine" Color="#2A2A2A"/>
    <SolidColorBrush x:Key="Text" Color="#F5F5F5"/>
    <SolidColorBrush x:Key="Muted" Color="#8F8F8F"/>
    <SolidColorBrush x:Key="Faint" Color="#5C5C5C"/>
    <SolidColorBrush x:Key="Primary" Color="#2563EB"/>
    <SolidColorBrush x:Key="Ring" Color="#3B82F6"/>
    <SolidColorBrush x:Key="Accent" Color="#60A5FA"/>
    <SolidColorBrush x:Key="AccentText" Color="#93C5FD"/>
    <SolidColorBrush x:Key="SwitchOff" Color="#333333"/>
    <SolidColorBrush x:Key="Warning" Color="#EAB308"/>
    <SolidColorBrush x:Key="Success" Color="#22C55E"/>
    <SolidColorBrush x:Key="Popup" Color="#171717"/>
    <SolidColorBrush x:Key="InfoRing" Color="#4A4A4A"/>
    <SolidColorBrush x:Key="Disc" Color="#EDEDED"/>
    <SolidColorBrush x:Key="DiscHover" Color="#FFFFFF"/>
    <SolidColorBrush x:Key="DiscPressed" Color="#C8C8C8"/>
    <SolidColorBrush x:Key="DiscGlyph" Color="#0A0A0A"/>
    <SolidColorBrush x:Key="TileLine" Color="#1C1C1C"/>
    <SolidColorBrush x:Key="TileHover" Color="#141414"/>
    <SolidColorBrush x:Key="TrackFill" Color="#D4D4D4"/>
    <SolidColorBrush x:Key="Thumb" Color="#FAFAFA"/>
    <SolidColorBrush x:Key="Ink" Color="#6B6B6B"/>

    <Style x:Key="StagePanel" TargetType="Border">
      <Setter Property="Background" Value="{DynamicResource Card}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource Line}"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="12"/>
      <Setter Property="Padding" Value="20,15,20,14"/>
    </Style>
    <Style x:Key="Section" TargetType="TextBlock">
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="FontSize" Value="16"/>
      <Setter Property="Margin" Value="2,26,0,0"/>
    </Style>
    <Style x:Key="Subheading" TargetType="TextBlock">
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="FontSize" Value="16"/>
    </Style>
    <Style x:Key="Divider" TargetType="Border">
      <Setter Property="Height" Value="1"/>
      <Setter Property="Background" Value="{DynamicResource Rule}"/>
      <Setter Property="Margin" Value="2,12,0,0"/>
    </Style>
    <Style x:Key="Caption" TargetType="TextBlock">
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Foreground" Value="{DynamicResource Muted}"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
    </Style>

    <Style TargetType="ToolTip">
      <Setter Property="Foreground" Value="{DynamicResource Text}"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="MaxWidth" Value="330"/>
      <Setter Property="HasDropShadow" Value="False"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ToolTip">
            <Border Background="{DynamicResource Popup}" BorderBrush="{DynamicResource ControlLine}" BorderThickness="1"
                    CornerRadius="6" Padding="10,7">
              <ContentPresenter>
                <ContentPresenter.Resources>
                  <Style TargetType="TextBlock">
                    <Setter Property="TextWrapping" Value="Wrap"/>
                  </Style>
                </ContentPresenter.Resources>
              </ContentPresenter>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <!-- The small "i": what a section does that its controls cannot say. -->
    <Style x:Key="Info" TargetType="Label">
      <Setter Property="Margin" Value="8,1,0,0"/>
      <Setter Property="Padding" Value="0"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
      <Setter Property="Cursor" Value="Help"/>
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="ToolTipService.InitialShowDelay" Value="120"/>
      <Setter Property="ToolTipService.ShowDuration" Value="60000"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Label">
            <Border x:Name="Ring" Width="16" Height="16" CornerRadius="8" Background="Transparent"
                    BorderBrush="{DynamicResource InfoRing}" BorderThickness="1">
              <TextBlock x:Name="Mark" Text="i" FontSize="11" FontWeight="SemiBold" Margin="0,-1,0,0"
                         Foreground="{DynamicResource Muted}" HorizontalAlignment="Center"
                         VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Ring" Property="BorderBrush" Value="{DynamicResource Ring}"/>
                <Setter TargetName="Mark" Property="Foreground" Value="{DynamicResource AccentText}"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Play" TargetType="Button">
      <Setter Property="Width" Value="32"/>
      <Setter Property="Height" Value="32"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Grid>
              <Ellipse x:Name="Disc" Fill="{DynamicResource Disc}" Stroke="Transparent" StrokeThickness="2">
                <Ellipse.Effect>
                  <DropShadowEffect x:Name="Glow" Color="#3B82F6" BlurRadius="9" ShadowDepth="0" Opacity="0.28"/>
                </Ellipse.Effect>
              </Ellipse>
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Disc" Property="Fill" Value="{DynamicResource DiscHover}"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="Disc" Property="Fill" Value="{DynamicResource DiscPressed}"/>
              </Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True">
                <Setter TargetName="Disc" Property="Stroke" Value="{DynamicResource Ring}"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter Property="Opacity" Value="0.3"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Repeat" TargetType="ToggleButton">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ToggleButton">
            <Grid Background="Transparent" Width="34" Height="34">
              <Path x:Name="Glyph" Stroke="{DynamicResource Muted}" StrokeThickness="1.6"
                    StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round"
                    HorizontalAlignment="Center" VerticalAlignment="Center"
                    Data="M2,8 V7 A3,3 0 0 1 5,4 H17 M14,1 L17,4 L14,7 M18,10 V11 A3,3 0 0 1 15,14 H3 M6,11 L3,14 L6,17"/>
              <Ellipse x:Name="Dot" Width="4" Height="4" Fill="{DynamicResource Accent}" HorizontalAlignment="Center"
                       VerticalAlignment="Bottom" Margin="0,0,2,0" Visibility="Hidden"/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Glyph" Property="Stroke" Value="{DynamicResource Text}"/>
              </Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="Glyph" Property="Stroke" Value="{DynamicResource Accent}"/>
                <Setter TargetName="Dot" Property="Visibility" Value="Visible"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter Property="Opacity" Value="0.3"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="Button">
      <Setter Property="Foreground" Value="{DynamicResource Text}"/>
      <Setter Property="Background" Value="{DynamicResource Control}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource ControlLine}"/>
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
                <Setter TargetName="Face" Property="Background" Value="{DynamicResource ControlHover}"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="Face" Property="Background" Value="{DynamicResource ControlActive}"/>
              </Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True">
                <Setter TargetName="Face" Property="BorderBrush" Value="{DynamicResource Ring}"/>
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
      <Setter Property="Foreground" Value="{DynamicResource Text}"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="BorderBrush" Value="Transparent"/>
      <Setter Property="Height" Value="68"/>
      <Setter Property="Margin" Value="0,0,8,8"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Grid>
              <Border x:Name="Face" Background="Transparent" BorderBrush="{DynamicResource TileLine}" BorderThickness="1"
                      CornerRadius="8"/>
              <!-- Lit by the window for the waveform that is on the stage. -->
              <Border Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                      BorderThickness="1" CornerRadius="8" Padding="11,12,8,10">
                <ContentPresenter/>
              </Border>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Face" Property="Background" Value="{DynamicResource TileHover}"/>
                <Setter TargetName="Face" Property="BorderBrush" Value="{DynamicResource ControlLine}"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="Face" Property="Background" Value="{DynamicResource Control}"/>
              </Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True">
                <Setter TargetName="Face" Property="BorderBrush" Value="{DynamicResource Ring}"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter Property="Opacity" Value="0.4"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <!-- As wide as a switch, so a column of these and of switches shares its edges. -->
    <Style x:Key="Try" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
      <Setter Property="Width" Value="38"/>
      <Setter Property="Height" Value="30"/>
      <Setter Property="Padding" Value="0"/>
      <Setter Property="ToolTip" Value="Play it"/>
    </Style>
    <!-- The drawing on a waveform tile: accent under the pointer, and when the
         window marks it as the one on the stage. -->
    <Style x:Key="TileGlyph" TargetType="Path">
      <Setter Property="Stroke" Value="{DynamicResource Ink}"/>
      <Setter Property="StrokeThickness" Value="2.5"/>
      <Setter Property="StrokeStartLineCap" Value="Round"/>
      <Setter Property="StrokeEndLineCap" Value="Round"/>
      <Style.Triggers>
        <DataTrigger Binding="{Binding IsMouseOver, RelativeSource={RelativeSource AncestorType=Button}}" Value="True">
          <Setter Property="Stroke" Value="{DynamicResource Accent}"/>
        </DataTrigger>
        <Trigger Property="Tag" Value="lit">
          <Setter Property="Stroke" Value="{DynamicResource Accent}"/>
        </Trigger>
      </Style.Triggers>
    </Style>
    <Style x:Key="Quiet" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="BorderBrush" Value="Transparent"/>
      <Setter Property="Foreground" Value="{DynamicResource Muted}"/>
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
                    Background="{DynamicResource SwitchOff}" BorderThickness="1" BorderBrush="Transparent">
              <Ellipse x:Name="Knob" Width="16" Height="16" Fill="#FAFAFA" HorizontalAlignment="Left"
                       Margin="2,0"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="Rail" Property="Background" Value="{DynamicResource Primary}"/>
                <Setter TargetName="Knob" Property="HorizontalAlignment" Value="Right"/>
              </Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True">
                <Setter TargetName="Rail" Property="BorderBrush" Value="{DynamicResource Ring}"/>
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
                              Background="{DynamicResource TrackFill}"/>
              </Track.DecreaseRepeatButton>
              <Track.IncreaseRepeatButton>
                <RepeatButton Command="Slider.IncreaseLarge" Style="{StaticResource SliderSide}"
                              Background="{DynamicResource SwitchOff}"/>
              </Track.IncreaseRepeatButton>
              <Track.Thumb>
                <Thumb Cursor="Hand">
                  <Thumb.Template>
                    <ControlTemplate TargetType="Thumb">
                      <Ellipse Width="16" Height="16" Fill="{DynamicResource Thumb}" Stroke="{DynamicResource Page}" StrokeThickness="1"/>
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
                        <Border Background="Transparent">
                          <Border x:Name="Grip" Background="{DynamicResource Muted}" Width="3" Margin="0,2"
                                  CornerRadius="2" Opacity="0.35"/>
                        </Border>
                        <ControlTemplate.Triggers>
                          <Trigger Property="IsMouseOver" Value="True">
                            <Setter TargetName="Grip" Property="Opacity" Value="0.85"/>
                            <Setter TargetName="Grip" Property="Width" Value="5"/>
                          </Trigger>
                          <Trigger Property="IsDragging" Value="True">
                            <Setter TargetName="Grip" Property="Opacity" Value="1"/>
                            <Setter TargetName="Grip" Property="Width" Value="5"/>
                          </Trigger>
                        </ControlTemplate.Triggers>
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
      <Setter Property="Foreground" Value="{DynamicResource Text}"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBoxItem">
            <Border x:Name="Row" Background="Transparent" CornerRadius="4" Padding="9,5">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsHighlighted" Value="True">
                <Setter TargetName="Row" Property="Background" Value="{DynamicResource ControlHover}"/>
              </Trigger>
              <Trigger Property="IsSelected" Value="True">
                <Setter Property="Foreground" Value="{DynamicResource AccentText}"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ComboBox">
      <Setter Property="Foreground" Value="{DynamicResource Text}"/>
      <Setter Property="Height" Value="30"/>
      <Setter Property="FontSize" Value="12"/>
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
                    <Border x:Name="Face" Background="{DynamicResource Control}"
                            BorderBrush="{DynamicResource ControlLine}" BorderThickness="1" CornerRadius="6">
                      <Path HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,1,9,0"
                            Data="M0,0 L4,4 L8,0" Stroke="{DynamicResource Muted}" StrokeThickness="1.5"/>
                    </Border>
                    <ControlTemplate.Triggers>
                      <Trigger Property="IsMouseOver" Value="True">
                        <Setter TargetName="Face" Property="Background" Value="{DynamicResource ControlHover}"/>
                      </Trigger>
                      <Trigger Property="IsChecked" Value="True">
                        <Setter TargetName="Face" Property="BorderBrush" Value="{DynamicResource Ring}"/>
                      </Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </ToggleButton.Template>
              </ToggleButton>
              <TextBlock x:Name="Selection" IsHitTestVisible="False" Margin="8,0,22,0" VerticalAlignment="Center"
                         TextTrimming="CharacterEllipsis"
                         Text="{Binding SelectionBoxItem, RelativeSource={RelativeSource TemplatedParent}}"/>
              <Popup x:Name="PART_Popup" Placement="Bottom" AllowsTransparency="True" Focusable="False"
                     PopupAnimation="Fade" IsOpen="{TemplateBinding IsDropDownOpen}">
                <Border Background="{DynamicResource Popup}" BorderBrush="{DynamicResource ControlLine}" BorderThickness="1"
                        CornerRadius="6" Padding="4" Margin="0,4,0,0"
                        MinWidth="{TemplateBinding ActualWidth}">
                  <ScrollViewer MaxHeight="182" VerticalScrollBarVisibility="Auto" CanContentScroll="True"
                                HorizontalScrollBarVisibility="Disabled" Focusable="False">
                    <StackPanel IsItemsHost="True"/>
                  </ScrollViewer>
                </Border>
              </Popup>
            </Grid>
            <ControlTemplate.Triggers>
              <!-- Only the closed picker uses short names. The menu and stored values stay intact. -->
              <Trigger Property="SelectedItem" Value="sharp state change">
                <Setter TargetName="Selection" Property="Text" Value="sharp state"/>
              </Trigger>
              <Trigger Property="SelectedItem" Value="damp state change">
                <Setter TargetName="Selection" Property="Text" Value="damp state"/>
              </Trigger>
              <Trigger Property="SelectedItem" Value="sharp collision">
                <Setter TargetName="Selection" Property="Text" Value="sharp hit"/>
              </Trigger>
              <Trigger Property="SelectedItem" Value="damp collision">
                <Setter TargetName="Selection" Property="Text" Value="damp hit"/>
              </Trigger>
              <Trigger Property="SelectedItem" Value="subtle collision">
                <Setter TargetName="Selection" Property="Text" Value="subtle hit"/>
              </Trigger>
              <Trigger Property="SelectedItem" Value="whisper collision">
                <Setter TargetName="Selection" Property="Text" Value="whisper hit"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter Property="Opacity" Value="0.4"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="WavePicker" TargetType="ComboBox" BasedOn="{StaticResource {x:Type ComboBox}}">
      <Setter Property="ToolTip" Value="{Binding SelectedItem, RelativeSource={RelativeSource Self}}"/>
    </Style>
  </Window.Resources>

  <Grid>
  <Viewbox x:Name="PageView" Stretch="Uniform" StretchDirection="DownOnly">
  <StackPanel x:Name="Page" Width="974" Margin="28,16,28,12">
    <DockPanel Margin="2,0,0,14">
      <Button x:Name="RefreshButton" DockPanel.Dock="Right" Content="Refresh" VerticalAlignment="Center"
              Height="30"/>
      <!-- Its face says what it is; the list says what it holds. -->
      <Grid DockPanel.Dock="Right" Margin="0,0,8,0" VerticalAlignment="Center">
        <ComboBox x:Name="ThemeBox" Width="76" Foreground="Transparent"
                  ToolTip="Follow Windows, or stay light or dark"/>
        <TextBlock Text="Theme" FontSize="12" Margin="10,0,0,1" VerticalAlignment="Center"
                   IsHitTestVisible="False"/>
      </Grid>
      <Image x:Name="LogoImage" DockPanel.Dock="Left" Width="46" Height="46" Margin="-2,0,14,0"
             VerticalAlignment="Center" RenderOptions.BitmapScalingMode="HighQuality" Visibility="Collapsed"/>
      <StackPanel VerticalAlignment="Center">
        <TextBlock x:Name="DeviceText" FontFamily="Segoe UI Variable Display, Segoe UI" FontSize="26"
                   FontWeight="SemiBold" Text="Looking for a mouse"/>
        <StackPanel Orientation="Horizontal" Margin="0,3,0,0">
          <Ellipse x:Name="StatusDot" Width="8" Height="8" Fill="{DynamicResource Muted}"
                   VerticalAlignment="Center" Margin="0,1,7,0"/>
          <TextBlock x:Name="RouteText" Style="{StaticResource Caption}"/>
        </StackPanel>
      </StackPanel>
    </DockPanel>

    <Grid>
    <Grid.ColumnDefinitions>
      <ColumnDefinition Width="512"/><ColumnDefinition Width="40"/><ColumnDefinition Width="422"/>
    </Grid.ColumnDefinitions>
    <StackPanel Grid.Column="0">
    <Border Style="{StaticResource StagePanel}">
      <StackPanel>
        <DockPanel>
          <CheckBox x:Name="EnabledBox" Style="{StaticResource Switch}" DockPanel.Dock="Right"/>
          <TextBlock Style="{StaticResource Subheading}" Text="Haptic feedback" VerticalAlignment="Center"
                     DockPanel.Dock="Left"/>
          <Label Style="{StaticResource Info}" HorizontalAlignment="Left"
                 ToolTip="The switch and the intensity are the mouse's own settings. They are kept in the mouse, so they also apply to every other program that makes it pulse, and they stay when this window is closed.&#x0a;&#x0a;Off means the mouse stays still for everything."/>
        </DockPanel>
        <Canvas x:Name="Stage" Height="80" Width="470" Margin="0,12,0,8" HorizontalAlignment="Center"/>
        <!-- What is on the stage, and the two things to do with it. -->
        <DockPanel>
          <Border DockPanel.Dock="Left" Background="{DynamicResource Page}" CornerRadius="20"
                  BorderBrush="{DynamicResource Line}" BorderThickness="1" Padding="2,1,4,1">
            <StackPanel Orientation="Horizontal">
              <Button x:Name="PlayButton" Style="{StaticResource Play}" ToolTip="Play">
                <Path x:Name="PlayGlyph" Fill="{DynamicResource DiscGlyph}" Data="M0,0 L9,6 L0,12 Z" Margin="3,0,0,0"/>
              </Button>
              <ToggleButton x:Name="RepeatButton" Style="{StaticResource Repeat}" Margin="2,0,0,0" ToolTip="Repeat"/>
            </StackPanel>
          </Border>
          <Label DockPanel.Dock="Right" Style="{StaticResource Info}" Margin="8,0,0,0"
                 ToolTip="Play sends the pattern named here to the mouse.&#x0a;&#x0a;With Repeat on it plays again and again, at the loop speed set below, until you press pause or close this window. Pick another waveform and the loop moves to it. A loop left alone ends after 30 minutes.&#x0a;&#x0a;A loop keeps the motor busy, so the battery runs down faster, and notifications are hard to tell apart from it."/>
          <TextBlock x:Name="StageLabel" VerticalAlignment="Center" Margin="12,0,0,1" FontSize="13"
                     Foreground="{DynamicResource Muted}" TextTrimming="CharacterEllipsis"/>
        </DockPanel>
        <Border Height="1" Background="{DynamicResource Line}" Margin="0,12,0,10"/>
        <Grid>
          <Grid.ColumnDefinitions>
            <ColumnDefinition Width="84"/><ColumnDefinition Width="*"/><ColumnDefinition Width="108"/>
          </Grid.ColumnDefinitions>
          <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/><RowDefinition Height="6"/><RowDefinition Height="Auto"/>
          </Grid.RowDefinitions>
          <TextBlock Text="Intensity" VerticalAlignment="Center"/>
          <Slider x:Name="IntensitySlider" Grid.Column="1" Minimum="0" Maximum="100" SmallChange="5" LargeChange="10"
                  TickFrequency="5" IsSnapToTickEnabled="True" VerticalAlignment="Center"/>
          <StackPanel Grid.Column="2" Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,0,-8,0">
            <TextBlock x:Name="IntensityText" VerticalAlignment="Center" Text="-"/>
            <Button x:Name="DefaultButton" Style="{StaticResource Quiet}" Content="Reset" Margin="8,0,0,0"/>
          </StackPanel>
          <TextBlock x:Name="LoopSpeedLabel" Grid.Row="2" Text="Loop speed" VerticalAlignment="Center"/>
          <Slider x:Name="LoopSpeed" Grid.Row="2" Grid.Column="1" Minimum="0" Maximum="100"
                  SmallChange="2" LargeChange="10" Value="54" VerticalAlignment="Center"/>
          <TextBlock x:Name="LoopSpeedText" Grid.Row="2" Grid.Column="2" TextAlignment="Right"
                     VerticalAlignment="Center"/>
        </Grid>
      </StackPanel>
    </Border>

    <TextBlock Style="{StaticResource Section}" Text="Feel a waveform"/>
    <!-- Two rows of four, with the scrollbar in the gap between the columns. -->
    <ScrollViewer x:Name="WaveScroll" Margin="0,12,-18,0" MaxHeight="152" CanContentScroll="True"
                  VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Focusable="False">
      <StackPanel x:Name="WaveformPanel" Width="520" HorizontalAlignment="Left"/>
    </ScrollViewer>
    </StackPanel>

    <StackPanel Grid.Column="2">
    <TextBlock Style="{StaticResource Section}" Margin="2,0,0,0" Text="Notify me"/>
    <Grid Margin="2,12,0,0">
      <Grid.ColumnDefinitions>
        <ColumnDefinition Width="*"/><ColumnDefinition Width="104"/>
        <ColumnDefinition Width="54"/><ColumnDefinition Width="38"/>
      </Grid.ColumnDefinitions>
      <Grid.RowDefinitions><RowDefinition/><RowDefinition/></Grid.RowDefinitions>
      <TextBlock Grid.Row="0" Text="When a turn finishes" VerticalAlignment="Center" Margin="0,0,0,8"/>
      <ComboBox x:Name="DoneWave" Style="{StaticResource WavePicker}" Grid.Row="0" Grid.Column="1" Margin="0,0,8,8"/>
      <ComboBox x:Name="DoneCount" Grid.Row="0" Grid.Column="2" Margin="0,0,8,8"/>
      <Button x:Name="DoneTest" Grid.Row="0" Grid.Column="3" Style="{StaticResource Try}" Margin="0,0,0,8">
        <Path Fill="{DynamicResource Text}" Data="M0,0 L8,5 L0,10 Z" Margin="2,0,0,0"/>
      </Button>
      <TextBlock Grid.Row="1" Text="When an agent waits" VerticalAlignment="Center"/>
      <ComboBox x:Name="AttentionWave" Style="{StaticResource WavePicker}" Grid.Row="1" Grid.Column="1" Margin="0,0,8,0"/>
      <ComboBox x:Name="AttentionCount" Grid.Row="1" Grid.Column="2" Margin="0,0,8,0"/>
      <Button x:Name="AttentionTest" Grid.Row="1" Grid.Column="3" Style="{StaticResource Try}">
        <Path Fill="{DynamicResource Text}" Data="M0,0 L8,5 L0,10 Z" Margin="2,0,0,0"/>
      </Button>
    </Grid>

    <Border Style="{StaticResource Divider}"/>
    <StackPanel Orientation="Horizontal" Margin="2,12,0,0">
      <TextBlock Style="{StaticResource Subheading}" Text="Send from"/>
      <Label Style="{StaticResource Info}"
             ToolTip="Switching an agent on adds a line to its own hooks file, so it runs this program when a turn ends or when it waits for you.&#x0a;&#x0a;Codex asks you to trust a new hook once: type /hooks in Codex and choose Trust.&#x0a;&#x0a;Antigravity only reports a finished turn."/>
    </StackPanel>
    <StackPanel x:Name="AgentPanel" Margin="2,4,0,0"/>

    <Border Style="{StaticResource Divider}"/>
    <StackPanel Orientation="Horizontal" Margin="2,12,0,0">
      <TextBlock Style="{StaticResource Subheading}" Text="Listen to apps"/>
      <Label Style="{StaticResource Info}"
             ToolTip="For apps that have no hooks: the mouse plays the pattern you pick when a chosen app shows a Windows notification.&#x0a;&#x0a;An app appears in this list once it has a notification waiting in the notification centre. Let it notify you once, then press Refresh.&#x0a;&#x0a;While an app is switched on, a small program keeps watch in the background and starts when you sign in. Switch every app off and it goes away.&#x0a;&#x0a;An app that only notifies while its window is in the background will only pulse then."/>
    </StackPanel>
    <TextBlock x:Name="NotifyCaption" Style="{StaticResource Caption}" Margin="2,5,0,0"
               Text="Only the app's name is read, never the message."/>
    <!-- Keep the scrollbar in the page margin so the switches stay aligned. -->
    <ScrollViewer x:Name="AppScroll" Margin="2,4,-14,0" MaxHeight="114" CanContentScroll="True"
                  VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Focusable="False">
      <StackPanel x:Name="NotifyPanel" Width="420" HorizontalAlignment="Left"/>
    </ScrollViewer>
    </StackPanel>
    </Grid>

    <Grid Margin="2,12,0,0">
    <DockPanel>
      <!-- The dijital lab mark: a semicolon drawn as two nodes and a tail. -->
      <Viewbox DockPanel.Dock="Right" Height="15" Margin="7,0,0,1" VerticalAlignment="Bottom"
               ToolTip="dijital lab">
        <Canvas Width="14" Height="28">
          <Ellipse Canvas.Left="3.6" Canvas.Top="0.6" Width="6.8" Height="6.8" Fill="{DynamicResource Disc}"/>
          <Ellipse Canvas.Left="3.6" Canvas.Top="12.1" Width="6.8" Height="6.8" Fill="{DynamicResource Disc}"/>
          <Path Data="M9.4,17.9 Q8.9,23.6 2.7,25.8" Stroke="{DynamicResource Disc}" StrokeThickness="2.2"
                StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
        </Canvas>
      </Viewbox>
      <TextBlock x:Name="SignatureText" DockPanel.Dock="Right" Style="{StaticResource Caption}"
                 Foreground="{DynamicResource Faint}" Margin="16,0,0,0" VerticalAlignment="Bottom"/>
      <TextBlock x:Name="MessageText" Style="{StaticResource Caption}" Foreground="{DynamicResource Warning}"
                 MinHeight="18"/>
    </DockPanel>
    <!-- One step shorter, one step taller: rows of waveforms, and apps to match. -->
    <StackPanel Orientation="Horizontal" HorizontalAlignment="Center" VerticalAlignment="Bottom">
      <Button x:Name="FoldButton" Style="{StaticResource Quiet}" Width="30" Height="20" Padding="0"
              ToolTip="Show fewer rows">
        <Path Stroke="{DynamicResource Muted}" StrokeThickness="1.6" Data="M0,5 L5,0 L10,5"
              StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round"/>
      </Button>
      <Button x:Name="UnfoldButton" Style="{StaticResource Quiet}" Width="30" Height="20" Padding="0"
              ToolTip="Show more rows">
        <Path Stroke="{DynamicResource Muted}" StrokeThickness="1.6" Data="M0,0 L5,5 L10,0"
              StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round"/>
      </Button>
    </StackPanel>
    </Grid>
  </StackPanel>
  </Viewbox>
  </Grid>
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

# WorkArea is in WPF units, including when Windows scales a 1080p display to 150%.
$window.MaxHeight = [Windows.SystemParameters]::WorkArea.Height
$window.MaxWidth = [Windows.SystemParameters]::WorkArea.Width
# Leave room for the title bar and frame when the available area is small.
$ui.PageView.MaxWidth = $window.MaxWidth - 24
$ui.PageView.MaxHeight = $window.MaxHeight - 48

if ($window.Icon) {
  # The largest drawing in the icon file, beside the name of the mouse.
  $ui.LogoImage.Source = $window.Icon.Decoder.Frames | Sort-Object PixelWidth -Descending | Select-Object -First 1
  $ui.LogoImage.Visibility = 'Visible'
}

$version = (Receive-Helper $script:early.version).Text
$ui.SignatureText.Text = if ($version -match '^\d+\.\d+') { "Open MX Haptics $version, by dijital lab" }
else { 'Open MX Haptics, by dijital lab' }

$script:loading = $false
$script:state = $null
$script:playing = $false
$script:loop = $null
$script:sweepStep = 2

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
# From a weak pulse to a strong one; Set-Theme gives them their colours.
$strengthBrushes = 0..9 | ForEach-Object { New-Object Windows.Media.SolidColorBrush }

function Update-Stage {
  $on = [bool]$ui.EnabledBox.IsChecked
  $scale = if ($on) { [Math]::Max(0.06, $ui.IntensitySlider.Value / 100) } else { 0.5 }
  Set-BarHeights $stageBars $script:stageSamples $ui.Stage.Height $scale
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
  $script:stagePattern = $pattern
  Update-Tiles
  $script:stageSamples = Get-Samples $pattern 59
  $ui.StageLabel.Text = Format-Pattern $pattern
  $script:lit = if ($Sweep) { 0 } else { 59 }
  Update-Stage
  if ($Sweep) { $sweepTimer.Start() }
}

$sweepTimer = New-Object Windows.Threading.DispatcherTimer
$sweepTimer.Interval = [TimeSpan]::FromMilliseconds(14)
$sweepTimer.Add_Tick({
  $script:lit = [Math]::Min(59, $script:lit + $script:sweepStep)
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
    'DoneTest', 'AttentionTest', 'PlayButton', 'RepeatButton') { $ui[$name].IsEnabled = $on }
  Set-Transport
}

# Slider 0..100 to the time from one start of the waveform to the next:
# two seconds at the slow end, a tenth of a second at the fast end.
function Get-LoopEvery { [int]([Math]::Round(2000 * [Math]::Pow(0.05, $ui.LoopSpeed.Value / 100) / 10) * 10) }
function Show-LoopSpeed { $ui.LoopSpeedText.Text = 'every {0:0.00} s' -f ((Get-LoopEvery) / 1000) }

# Play or pause on the button, and the speed row lit only while it matters.
function Set-Transport {
  $looping = [bool]$script:loop
  $ui.PlayGlyph.Data = [Windows.Media.Geometry]::Parse($(if ($looping) { 'M0,0 H3.5 V12 H0 Z M7,0 H10.5 V12 H7 Z' } else { 'M0,0 L9,6 L0,12 Z' }))
  $ui.PlayGlyph.Margin = if ($looping) { '0' } else { '3,0,0,0' }
  $ui.PlayButton.ToolTip = if ($looping) { 'Pause' } else { 'Play' }
  $repeat = [bool]$ui.RepeatButton.IsChecked -and $ui.RepeatButton.IsEnabled
  $ui.LoopSpeed.IsEnabled = $repeat
  $ui.LoopSpeedLabel.Opacity = $ui.LoopSpeedText.Opacity = if ($repeat) { 1 } else { 0.58 }
}

# What this window remembers: the theme, what the stage held, how fast a loop ran.
$script:settings = @{ theme = 'system'; every = 400; pattern = 'wave'; rows = 4 }
if (Test-Path $windowPath) {
  try {
    $saved = [IO.File]::ReadAllText($windowPath) | ConvertFrom-Json
    if ('system', 'light', 'dark' -contains $saved.theme) { $script:settings.theme = [string]$saved.theme }
    if ($saved.rows -ge 1 -and $saved.rows -le 4) { $script:settings.rows = [int]$saved.rows }
    if ($saved.every -ge 100 -and $saved.every -le 2000) { $script:settings.every = [int]$saved.every }
    if ($saved.pattern) { $script:settings.pattern = [string]$saved.pattern }
  } catch { }
}

function Save-Window {
  # Without a mouse the stage holds nothing worth keeping; the rest still is.
  if ($script:state) {
    $script:settings.every = Get-LoopEvery
    if ($script:stagePattern) { $script:settings.pattern = [string]$script:stagePattern }
  }
  [IO.File]::WriteAllText($windowPath, ([ordered]@{
        theme = $script:settings.theme; rows = $script:settings.rows
        every = $script:settings.every; pattern = $script:settings.pattern
      } | ConvertTo-Json))
}

$tileLine = New-Object Windows.Media.SolidColorBrush ([Windows.Media.Color]::FromArgb(0xB0, 0x3B, 0x82, 0xF6))
$tileFill = New-Object Windows.Media.SolidColorBrush ([Windows.Media.Color]::FromArgb(0x1C, 0x3B, 0x82, 0xF6))
$clear = [Windows.Media.Brushes]::Transparent

$script:waveTiles = @()

# The tile of the waveform on the stage carries the accent.
function Update-Tiles {
  foreach ($tile in $script:waveTiles) {
    $lit = ([string]$tile.Tag -eq $script:stagePattern)
    $tile.BorderBrush = if ($lit) { $tileLine } else { $clear }
    $tile.Background = if ($lit) { $tileFill } else { $clear }
    $tile.Content.Children[0].Tag = if ($lit) { 'lit' } else { $null }
  }
}

function Stop-Loop {
  $loopTimer.Stop()
  $script:sweepStep = 2
  if ($script:loop) {
    try {
      if (-not $script:loop.HasExited) {
        # The helper ends when its input closes; the kill is for one that does not.
        $script:loop.StandardInput.Close()
        if (-not $script:loop.WaitForExit(400)) { $script:loop.Kill() }
      }
    } catch { }
    $script:loop.Dispose()
    $script:loop = $null
  }
  Set-Transport
}

function Start-Loop([string]$pattern) {
  Stop-Loop
  if (-not $pattern) { return }
  $every = Get-LoopEvery
  # Thirty minutes: long enough to mean it, short enough for a forgotten one.
  $start = New-Object Diagnostics.ProcessStartInfo $exe, "--loop --until-eof --every $every --for 1800 $pattern"
  $start.UseShellExecute = $false
  $start.CreateNoWindow = $true
  $start.RedirectStandardError = $true
  $start.RedirectStandardInput = $true
  $script:loop = [Diagnostics.Process]::Start($start)
  $script:loopEvery = $every
  $script:loopWave = $pattern
  $script:loopBeat = [Diagnostics.Stopwatch]::StartNew()
  # A fast loop gets a fast sweep, so the picture keeps up with the motor.
  $script:sweepStep = [Math]::Max(2, [int][Math]::Ceiling(59 * 14 / ($every * 0.7)))
  Show-Message ''
  Show-Pattern $pattern -Sweep
  Set-Transport
  $loopTimer.Start()
}

# What the play button and the waveform tiles do: once, or again and again.
function Invoke-Stage([string]$pattern) {
  if ($ui.RepeatButton.IsChecked) { Start-Loop $pattern } else { Invoke-Play $pattern }
}

$loopTimer = New-Object Windows.Threading.DispatcherTimer
$loopTimer.Interval = [TimeSpan]::FromMilliseconds(40)
$loopTimer.Add_Tick({
  if (-not $script:loop) { $loopTimer.Stop(); return }
  if ($script:loop.HasExited) {
    $failed = $script:loop.ExitCode -ne 0
    $text = $script:loop.StandardError.ReadToEnd().Trim()
    Stop-Loop
    if (-not $failed) { Show-Message '' }
    elseif ($script:state -and -not $script:state.enabled) {
      Show-Message 'Haptic feedback is off, so the mouse stays still.'
    }
    else { Show-Message $text }
    return
  }
  if ($script:loopBeat.ElapsedMilliseconds -ge $script:loopEvery) {
    $script:loopBeat.Restart()
    Show-Pattern $script:loopWave -Sweep
  }
})

# A change made while a loop runs takes effect once the hand has rested.
$loopChange = New-Object Windows.Threading.DispatcherTimer
$loopChange.Interval = [TimeSpan]::FromMilliseconds(300)
$loopChange.Add_Tick({
  $loopChange.Stop()
  Save-Window
  if ($script:loop) { Start-Loop $script:loopWave }
})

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
    $ui.StatusDot.SetResourceReference([Windows.Shapes.Shape]::FillProperty, 'Muted')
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
    $ui.StatusDot.SetResourceReference([Windows.Shapes.Shape]::FillProperty, 'Success')
    $ui.EnabledBox.IsChecked = [bool]$state.enabled
    $ui.IntensitySlider.TickFrequency = if ($state.levels -eq 'quarters') { 25 } else { 5 }
    $ui.IntensitySlider.Value = [double]$state.intensity
    $ui.IntensityText.Text = "$($state.intensity) %"
    $ui.DefaultButton.ToolTip = "Back to the mouse's own $($state.default_intensity) %"
    Set-DeviceControls $true
    $ui.IntensitySlider.IsEnabled = ($state.levels -ne 'unknown')

    if ($script:waveTiles.Count -eq 0) {
      $tileStyle = $window.FindResource('Tile')
      $glyphStyle = $window.FindResource('TileGlyph')
      foreach ($id in $state.waveforms) {
        # One path of round-capped strokes: a tenth of the work of 24 shapes.
        $glyph = New-Object Windows.Shapes.Path
        $glyph.Height = 22
        $glyph.Width = 96
        $glyph.HorizontalAlignment = 'Left'
        $glyph.Style = $glyphStyle
        $samples = Get-Samples ([string]$id) 24
        $strokes = New-Object Text.StringBuilder
        for ($i = 0; $i -lt 24; $i++) {
          $half = [Math]::Max(0.005, ($samples[$i] * 22 - 2.5) / 2)
          [void]$strokes.AppendFormat([Globalization.CultureInfo]::InvariantCulture,
            'M{0},{1} L{0},{2} ', ($i * 4 + 1.25), (11 - $half), (11 + $half))
        }
        $glyph.Data = [Windows.Media.Geometry]::Parse($strokes.ToString())
        $label = New-Object Windows.Controls.TextBlock
        $label.Text = Format-Wave $id
        $label.FontSize = 12
        $label.Margin = '0,5,0,0'
        $label.TextTrimming = 'CharacterEllipsis'
        $content = New-Object Windows.Controls.StackPanel
        [void]$content.Children.Add($glyph)
        [void]$content.Children.Add($label)
        $button = New-Object Windows.Controls.Button
        $button.Style = $tileStyle
        $button.Content = $content
        $button.Tag = [string]$id
        $button.ToolTip = "Play $(Format-Wave $id)"
        if ($script:waveTiles.Count % 4 -eq 0) {
          $tileRow = [Windows.Controls.Primitives.UniformGrid]::new()
          $tileRow.Columns = 4
          [void]$ui.WaveformPanel.Children.Add($tileRow)
        }
        [void]$tileRow.Children.Add($button)
        $script:waveTiles += $button
      }
      foreach ($box in $ui.DoneWave, $ui.AttentionWave) {
        foreach ($id in $state.waveforms) { [void]$box.Items.Add((Format-Wave $id)) }
      }
      $stage = $script:settings
      $ui.LoopSpeed.Value = [Math]::Round(100 * [Math]::Log($stage.every / 2000) / [Math]::Log(0.05))
      $presets = Read-Presets
      Select-Pattern $ui.DoneWave $ui.DoneCount $presets.done
      Select-Pattern $ui.AttentionWave $ui.AttentionCount $presets.attention
      # The stage opens on what it held last, if this mouse still offers it.
      $known = @($stage.pattern.Split(',') | Where-Object { $state.waveforms -notcontains $_ }).Count -eq 0
      Show-Pattern $(if ($known) { $stage.pattern } else { [string]$state.waveforms[0] })
      # Restore the selected tile as well as the preview.
      $selected = [Array]::IndexOf($state.waveforms, $script:stagePattern)
      if ($selected -ge 8) { $ui.WaveScroll.ScrollToVerticalOffset([Math]::Floor($selected / 4)) }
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
    $row.Margin = '0,8,0,0'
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
    if (-not $agent.installed) { $title.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'Muted') }
    if ($agent.elsewhere) { $caption.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'Warning') }
    [void]$text.Children.Add($title)
    [void]$text.Children.Add($caption)
    [void]$row.Children.Add($text)
    [void]$ui.AgentPanel.Children.Add($row)
  }
}

# Apps that have a notification in the notification centre right now, as
# id -> name. Only who sent each one is read. $null when Windows refuses.
$toastScript = {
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
function Get-ToastApps {
  $first = $script:toastJob
  if (-not $first) { return (& $toastScript) }
  # The first look was started beside the window; take its answer.
  $script:toastJob = $null
  try { @($first.Shell.EndInvoke($first.Handle))[0] } catch { $null } finally { $first.Shell.Dispose() }
}
if (-not $script:toastJob) {
  $shell = [powershell]::Create()
  [void]$shell.AddScript($toastScript.ToString())
  $script:toastJob = @{ Shell = $shell; Handle = $shell.BeginInvoke() }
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
# Starting it and registering it are the watcher's own business; this window
# only says which of the two it wants.
function Sync-Watcher($apps) {
  if (-not (Test-Path $watchExe)) {
    if ($apps.Count -gt 0) { Show-Message 'mx-haptic-watch.exe is missing, so no app is listened to.' }
    return
  }
  if ($apps.Count -gt 0) { & $watchExe enable } else { & $watchExe disable }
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
    if ($part) { $part.Opacity = if ($on) { 1 } else { 0.72 } }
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
  $waveLabels = @($waveforms | ForEach-Object { Format-Wave $_ })
  $wasLoading = $script:loading
  $script:loading = $true
  try {
    foreach ($id in $rows.Keys) {
      $entry = if ($saved.Contains($id)) { $saved[$id] }
      else { @{ name = $rows[$id]; pattern = $defaultAppPattern; on = $false } }
      $dim = if ($entry.on) { 1 } else { 0.72 }

      # The same columns as "Notify me", so the two lists line up.
      $row = New-Object Windows.Controls.Grid
      $row.Margin = '0,8,0,0'
      foreach ($width in -1, 104, 54, 38) {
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
      [Windows.Controls.Grid]::SetColumn($switch, 3)
      $parts.switch = $switch
      [void]$row.Children.Add($switch)

      # Every app carries its own pattern, so each one can be told apart.
      if ($waveforms.Count -gt 0) {
        $waveBox = New-Object Windows.Controls.ComboBox
        $waveBox.Style = $window.FindResource('WavePicker')
        $waveBox.ItemsSource = $waveLabels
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
          [Windows.Controls.Grid]::SetColumn($box, $column)
          $column++
          [void]$row.Children.Add($box)
        }
      }
      [void]$ui.NotifyPanel.Children.Add($row)
    }
  } finally { $script:loading = $wasLoading }
  # Brings the watcher back after a sign-out, an update or a crash.
  if (-not $SelfTest -and $null -ne $seen) { Sync-Watcher (Get-OnApps $saved) }
}

function Update-State {
  Show-Message ''
  $early = $script:early
  $script:early = $null
  $status = if ($early) { Receive-Helper $early.status } else { Invoke-Haptic @('--status') }
  # A mouse that had dozed off can miss the first look; the second finds it.
  if (-not $status.Ok) { $status = Invoke-Haptic @('--status') }
  Update-FromStatus $status
  Update-Agents $(if ($early) { Receive-Helper $early.agents } else { Invoke-Haptic @('agents') })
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
  if (-not $ui.EnabledBox.IsChecked) { Stop-Loop }
  $switch = if ($ui.EnabledBox.IsChecked) { @('--on', 'damp_state_change') } else { @('--off') }
  Show-Message ''
  Update-FromStatus (Invoke-Haptic $switch)
})
$ui.DefaultButton.Add_Click({
  if ($script:state) { $ui.IntensitySlider.Value = [double]$script:state.default_intensity }
})
$ui.RefreshButton.Add_Click({ Update-State; Update-Fold })
# One handler for every tile and one pair for every app row. Binding a script
# to an event is slow in PowerShell, and one for each control made the window
# open late.
$ui.WaveformPanel.AddHandler([Windows.Controls.Primitives.ButtonBase]::ClickEvent,
  [Windows.RoutedEventHandler] { param($sender, $e)
    if ($e.OriginalSource -is [Windows.Controls.Button] -and $e.OriginalSource.Tag) {
      Invoke-Stage ([string]$e.OriginalSource.Tag)
    } })
$appSwitched = [Windows.RoutedEventHandler] { param($sender, $e)
  if (-not $script:loading -and $e.OriginalSource.Tag -is [hashtable]) { [void](Save-AppRow $e.OriginalSource.Tag) }
}
# Checked and Unchecked, not Click: they also fire when something other than
# the pointer flips the switch.
$ui.NotifyPanel.AddHandler([Windows.Controls.Primitives.ToggleButton]::CheckedEvent, $appSwitched)
$ui.NotifyPanel.AddHandler([Windows.Controls.Primitives.ToggleButton]::UncheckedEvent, $appSwitched)
$ui.NotifyPanel.AddHandler([Windows.Controls.Primitives.Selector]::SelectionChangedEvent,
  [Windows.Controls.SelectionChangedEventHandler] { param($sender, $e)
    if ($script:loading -or $e.OriginalSource.Tag -isnot [hashtable]) { return }
    # Played at once: that is how you feel which one you picked.
    Invoke-Play (Save-AppRow $e.OriginalSource.Tag)
  })
Show-LoopSpeed
$ui.PlayButton.Add_Click({ if ($script:loop) { Stop-Loop } else { Invoke-Stage $script:stagePattern } })
# Checked and Unchecked, not Click: they also fire when something other than
# the pointer flips the switch.
$ui.RepeatButton.Add_Checked({ Set-Transport })
$ui.RepeatButton.Add_Unchecked({ Stop-Loop })
$ui.LoopSpeed.Add_ValueChanged({
  Show-LoopSpeed
  if (-not $script:loading) { $loopChange.Stop(); $loopChange.Start() }
})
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

# Two palettes. The names before Rest are brushes the window's XAML asks for;
# the last five colour what this script draws itself.
$themes = @{
  dark  = @{
    Page = '#0A0A0A'; Card = '#121212'; Line = '#232323'; Rule = '#1A1A1A'
    Control = '#1C1C1C'; ControlHover = '#262626'; ControlActive = '#2E2E2E'; ControlLine = '#2A2A2A'
    Text = '#F5F5F5'; Muted = '#8F8F8F'; Faint = '#5C5C5C'; Primary = '#2563EB'
    Ring = '#3B82F6'; Accent = '#60A5FA'; AccentText = '#93C5FD'; SwitchOff = '#333333'
    Warning = '#EAB308'; Success = '#22C55E'; Popup = '#171717'; InfoRing = '#4A4A4A'
    Disc = '#EDEDED'; DiscHover = '#FFFFFF'; DiscPressed = '#C8C8C8'; DiscGlyph = '#0A0A0A'
    TileLine = '#1C1C1C'; TileHover = '#141414'; TrackFill = '#D4D4D4'; Thumb = '#FAFAFA'
    Rest = '#2A2A2A'; Off = '#3D3D3D'; Ink = '#6B6B6B'; Weak = '#2563EB'
    Strong = '#93C5FD'
  }
  light = @{
    Page = '#F4F4F1'; Card = '#FFFFFF'; Line = '#E2E2DD'; Rule = '#E4E4DF'
    Control = '#FFFFFF'; ControlHover = '#EEEEEA'; ControlActive = '#E2E2DD'; ControlLine = '#D2D2CC'
    Text = '#171717'; Muted = '#666662'; Faint = '#9A9A95'; Primary = '#2563EB'
    Ring = '#3B82F6'; Accent = '#2563EB'; AccentText = '#1D4ED8'; SwitchOff = '#C4C4BE'
    Warning = '#A16207'; Success = '#16A34A'; Popup = '#FFFFFF'; InfoRing = '#B0B0AA'
    Disc = '#1F1F1F'; DiscHover = '#000000'; DiscPressed = '#3A3A3A'; DiscGlyph = '#FFFFFF'
    TileLine = '#DEDED9'; TileHover = '#FAFAF8'; TrackFill = '#3A3A3A'; Thumb = '#1F1F1F'
    Rest = '#DCDCD6'; Off = '#B4B4AE'; Ink = '#9A9A95'; Weak = '#93C5FD'
    Strong = '#1D4ED8'
  }
}
$script:palette = $themes.dark
$script:themeName = ''

function Get-Color([string]$hex) { [Windows.Media.ColorConverter]::ConvertFromString($hex) }

# What Windows is set to for apps; dark when it does not say.
function Get-SystemTheme {
  try {
    $key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
    if ((Get-ItemProperty $key -ErrorAction Stop).AppsUseLightTheme -eq 1) { return 'light' }
  } catch { }
  'dark'
}

function Set-TitleBar {
  # The title bar follows the page (Windows 10 2004 and later).
  $handle = (New-Object Windows.Interop.WindowInteropHelper $window).Handle
  if ($handle -eq [IntPtr]::Zero) { return }
  $dark = [int]($script:themeName -ne 'light')
  [void][OpenMxHaptics.Dwm]::DwmSetWindowAttribute($handle, 20, [ref]$dark, 4)
}

function Set-Theme([string]$choice) {
  $name = if ($choice -eq 'light' -or $choice -eq 'dark') { $choice } else { Get-SystemTheme }
  if ($name -eq $script:themeName) { return }
  $script:themeName = $name
  $script:palette = $themes[$name]
  foreach ($key in $script:palette.Keys) {
    if ($window.Resources.Contains($key)) {
      # ::new, not New-Object: the latter hands over a wrapped object that WPF refuses.
      $window.Resources[$key] = [Windows.Media.SolidColorBrush]::new((Get-Color $script:palette[$key]))
    }
  }
  $restBrush.Color = Get-Color $script:palette.Rest
  $offBrush.Color = Get-Color $script:palette.Off
  $weak = Get-Color $script:palette.Weak
  $strong = Get-Color $script:palette.Strong
  for ($i = 0; $i -lt 10; $i++) {
    $t = $i / 9.0
    $strengthBrushes[$i].Color = [Windows.Media.Color]::FromRgb(
      [byte]($weak.R + ($strong.R - $weak.R) * $t), [byte]($weak.G + ($strong.G - $weak.G) * $t),
      [byte]($weak.B + ($strong.B - $weak.B) * $t))
  }
  Update-Tiles
  Update-Stage
  Set-TitleBar
}

foreach ($choice in 'System', 'Light', 'Dark') { [void]$ui.ThemeBox.Items.Add($choice) }
$ui.ThemeBox.SelectedItem = (Get-Culture).TextInfo.ToTitleCase($script:settings.theme)
Set-Theme $script:settings.theme
$ui.ThemeBox.Add_SelectionChanged({
  $script:settings.theme = ([string]$ui.ThemeBox.SelectedItem).ToLower()
  Set-Theme $script:settings.theme
  Save-Window
})
# Windows may have changed its own theme while this window was in the back.
$window.Add_Activated({ if ($script:settings.theme -eq 'system') { Set-Theme 'system' } })

# The window comes in steps: four rows of waveforms down to one, each with as
# many apps as end level with them. It opens at the tallest step the screen
# has room for, no taller than the one chosen last with the two buttons.
$appsForRows = @{ 1 = 1; 2 = 3; 3 = 5 }
$script:rows = 4

function Get-MaxRows { [Math]::Max(1, [int][Math]::Ceiling($script:waveTiles.Count / 4)) }

function Set-ListHeights([int]$rows) {
  $open = $rows -ge (Get-MaxRows)
  $ui.WaveScroll.MaxHeight = if ($open) { [double]::PositiveInfinity } else { 76 * $rows }
  $ui.AppScroll.MaxHeight = if ($open) { [double]::PositiveInfinity } else { 38 * $appsForRows[$rows] }
}

function Test-Fits([int]$rows) {
  Set-ListHeights $rows
  $ui.Page.Measure([Windows.Size]::new([double]::PositiveInfinity, [double]::PositiveInfinity))
  $fits = ($ui.Page.DesiredSize.Height + 48) -le [Windows.SystemParameters]::WorkArea.Height
  Set-ListHeights $script:rows
  $fits
}

function Set-Rows([int]$rows) {
  $script:rows = [Math]::Min([Math]::Max($rows, 1), (Get-MaxRows))
  Set-ListHeights $script:rows
  if ($script:state) {
    # Keep the waveform on the stage in sight.
    $row = [Math]::Floor([Array]::IndexOf($script:state.waveforms, $script:stagePattern) / 4)
    $ui.WaveScroll.ScrollToVerticalOffset([Math]::Max(0, $row - $script:rows + 1))
  }
  $ui.FoldButton.IsEnabled = $script:rows -gt 1
  $ui.UnfoldButton.IsEnabled = $script:rows -lt (Get-MaxRows) -and (Test-Fits ($script:rows + 1))
}

function Update-Fold {
  $rows = [Math]::Min($script:settings.rows, (Get-MaxRows))
  while ($rows -gt 1 -and -not (Test-Fits $rows)) { $rows-- }
  Set-Rows $rows
}

$ui.FoldButton.Add_Click({ $script:settings.rows = $script:rows - 1; Set-Rows $script:settings.rows; Save-Window })
$ui.UnfoldButton.Add_Click({ $script:settings.rows = $script:rows + 1; Set-Rows $script:settings.rows; Save-Window })

Set-DeviceControls $false
Update-State
Update-Fold

if ($SelfTest) {
  [pscustomobject]@{
    Device    = $ui.DeviceText.Text
    Route     = $ui.RouteText.Text
    Enabled   = $ui.EnabledBox.IsChecked
    Intensity = $ui.IntensityText.Text
    Stage     = $ui.StageLabel.Text
    Waveforms = $script:waveTiles.Count
    Done      = Get-Pattern $ui.DoneWave $ui.DoneCount
    Attention = Get-Pattern $ui.AttentionWave $ui.AttentionCount
    Apps      = $ui.NotifyPanel.Children.Count
    Listening = ((Get-OnApps (Read-NotifyApps)).Values | ForEach-Object { "$($_.name)=$($_.pattern)" }) -join '; '
    Agents    = $ui.AgentPanel.Children.Count
    Fold      = "rows $($script:rows), page $([int]$ui.Page.DesiredSize.Height) of $([int][Windows.SystemParameters]::WorkArea.Height)"
    Loop      = "repeat $($ui.RepeatButton.IsChecked), $($ui.LoopSpeedText.Text)"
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

$window.Add_Closing({ Stop-Loop; Save-Window })
$window.Add_SourceInitialized({ Set-TitleBar })
# Started from a hidden console, the window would open behind whatever has
# focus: raise it once.
$window.Add_ContentRendered({
  $window.Topmost = $true
  [void]$window.Activate()
  $window.Topmost = $false
})
[void]$window.ShowDialog()
