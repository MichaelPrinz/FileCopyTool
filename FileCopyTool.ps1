<#
Build .exe (run once in PowerShell from this folder):
    Install-Module ps2exe -Scope CurrentUser
    Invoke-ps2exe .\FileCopyTool.ps1 .\FileCopyTool.exe -noConsole -STA -title 'FileCopyTool'
-noConsole hides the console window, -STA is required for WPF.
The exe uses its own folder as default source directory.
#>

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class FileCopyFolderPicker {
  [ComImport, Guid("42F85136-DB7E-439C-85F1-E4075D135FC8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  private interface IFileDialog {
    [PreserveSig] int Show(IntPtr owner);
    void SetFileTypes(uint count, IntPtr filters);
    void SetFileTypeIndex(uint index);
    void GetFileTypeIndex(out uint index);
    void Advise(IntPtr events, out uint cookie);
    void Unadvise(uint cookie);
    void SetOptions(uint options);
    void GetOptions(out uint options);
    void SetDefaultFolder(IShellItem folder);
    void SetFolder(IShellItem folder);
    void GetFolder(out IShellItem folder);
    void GetCurrentSelection(out IShellItem item);
    void SetFileName([MarshalAs(UnmanagedType.LPWStr)] string name);
    void GetFileName([MarshalAs(UnmanagedType.LPWStr)] out string name);
    void SetTitle([MarshalAs(UnmanagedType.LPWStr)] string title);
    void SetOkButtonLabel([MarshalAs(UnmanagedType.LPWStr)] string text);
    void SetFileNameLabel([MarshalAs(UnmanagedType.LPWStr)] string text);
    void GetResult(out IShellItem item);
  }
  [ComImport, Guid("43826D1E-E718-42EE-BC55-A1E261C37BFE"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  private interface IShellItem {
    void BindToHandler(IntPtr context, ref Guid handler, ref Guid interfaceId, out IntPtr result);
    void GetParent(out IShellItem parent);
    void GetDisplayName(uint format, [MarshalAs(UnmanagedType.LPWStr)] out string name);
    void GetAttributes(uint mask, out uint attributes);
    void Compare(IShellItem other, uint hint, out int order);
  }
  [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)]
  private static extern void SHCreateItemFromParsingName(string path, IntPtr context, ref Guid interfaceId, out IShellItem item);

  public static string Show(IntPtr owner, string initialDirectory) {
    IFileDialog dialog = null;
    IShellItem folder = null;
    IShellItem selected = null;
    try {
      dialog = (IFileDialog)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("DC1C5A9C-E88A-4DDE-A5A1-60F82A20AEF7")));
      uint options;
      dialog.GetOptions(out options);
      dialog.SetOptions(options | 0x20u | 0x40u | 0x800u);
      dialog.SetTitle("Choose folder");
      dialog.SetOkButtonLabel("Select folder");
      if (System.IO.Directory.Exists(initialDirectory)) {
        Guid shellItemId = typeof(IShellItem).GUID;
        SHCreateItemFromParsingName(initialDirectory, IntPtr.Zero, ref shellItemId, out folder);
        dialog.SetFolder(folder);
      }
      int result = dialog.Show(owner);
      if (result == unchecked((int)0x800704C7)) { return null; }
      Marshal.ThrowExceptionForHR(result);
      dialog.GetResult(out selected);
      string path;
      selected.GetDisplayName(0x80058000u, out path);
      return path;
    } finally {
      if (selected != null) { Marshal.ReleaseComObject(selected); }
      if (folder != null) { Marshal.ReleaseComObject(folder); }
      if (dialog != null) { Marshal.ReleaseComObject(dialog); }
    }
  }
}
'@

if ([Threading.Thread]::CurrentThread.GetApartmentState() -ne [Threading.ApartmentState]::STA) {
    $hostExe = (Get-Process -Id $PID).Path
    Start-Process -FilePath $hostExe -ArgumentList '-NoProfile', '-STA', '-File', "`"$PSCommandPath`"" -WindowStyle Hidden
    return
}

[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="File Search &amp; Copy" Width="940" Height="800" MinWidth="700" MinHeight="600"
        WindowStartupLocation="Manual" Background="#F6F7F9"
        FontFamily="Segoe UI" FontSize="13" Foreground="#202A33">
  <Window.Resources>
    <SolidColorBrush x:Key="Accent" Color="#087F8C"/>
    <SolidColorBrush x:Key="AccentSoft" Color="#E7F2F2"/>

    <Style x:Key="Card" TargetType="Border">
      <Setter Property="Background" Value="White"/>
      <Setter Property="BorderBrush" Value="#D8DDE1"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="6"/>
      <Setter Property="Padding" Value="14,9"/>
      <Setter Property="Margin" Value="0,0,0,8"/>
    </Style>

    <Style x:Key="Header" TargetType="TextBlock">
      <Setter Property="Foreground" Value="#64717D"/>
      <Setter Property="Margin" Value="0,0,0,6"/>
      <Setter Property="FontWeight" Value="Bold"/>
      <Setter Property="FontSize" Value="11"/>
    </Style>

    <Style x:Key="Label" TargetType="TextBlock">
      <Setter Property="VerticalAlignment" Value="Center"/>
      <Setter Property="Margin" Value="0,0,12,0"/>
    </Style>

    <Style TargetType="TextBox">
      <Setter Property="Padding" Value="9,6"/>
      <Setter Property="Margin" Value="0,3"/>
      <Setter Property="Background" Value="White"/>
      <Setter Property="BorderBrush" Value="#D8DDE1"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="VerticalContentAlignment" Value="Center"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="TextBox">
            <Border x:Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                    BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="6">
              <Grid>
                <ScrollViewer x:Name="PART_ContentHost" Margin="{TemplateBinding Padding}" VerticalAlignment="Center"/>
                <TextBlock x:Name="Placeholder" Text="{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}"
                           Foreground="#87939C" Margin="{TemplateBinding Padding}" Padding="3,0,0,0"
                           VerticalAlignment="Center" IsHitTestVisible="False" Visibility="Collapsed"/>
              </Grid>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="Text" Value="">
                <Setter TargetName="Placeholder" Property="Visibility" Value="Visible"/>
              </Trigger>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="BorderBrush" Value="#A8B5BD"/>
              </Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True">
                <Setter TargetName="Bd" Property="BorderBrush" Value="{StaticResource Accent}"/>
                <Setter TargetName="Bd" Property="BorderThickness" Value="1.5"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="Button">
      <Setter Property="Background" Value="White"/>
      <Setter Property="BorderBrush" Value="#D8DDE1"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Foreground" Value="#253039"/>
      <Setter Property="Padding" Value="13,8"/>
      <Setter Property="MinHeight" Value="38"/>
      <Setter Property="Margin" Value="8,3,0,3"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="6" Padding="{TemplateBinding Padding}">
              <StackPanel Orientation="Horizontal" HorizontalAlignment="Center" VerticalAlignment="Center">
                <TextBlock Text="{TemplateBinding Tag}" FontFamily="Segoe MDL2 Assets" FontSize="14" Margin="0,0,8,0" VerticalAlignment="Center"/>
                <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center" RecognizesAccessKey="True"/>
              </StackPanel>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="BorderBrush" Value="{StaticResource Accent}"/>
                <Setter TargetName="Bd" Property="Background" Value="{StaticResource AccentSoft}"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="Bd" Property="Opacity" Value="0.7"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter TargetName="Bd" Property="Opacity" Value="0.4"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="AccentButton" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
      <Setter Property="Background" Value="{StaticResource Accent}"/>
      <Setter Property="BorderBrush" Value="{StaticResource Accent}"/>
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Padding" Value="18,9"/>
    </Style>

    <Style TargetType="CheckBox">
      <Setter Property="Margin" Value="0,4,20,4"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <StackPanel x:Name="CheckContent" Orientation="Horizontal">
              <Border x:Name="CheckFrame" Width="18" Height="18" CornerRadius="4" Background="White" BorderBrush="#B9C3CA" BorderThickness="1" VerticalAlignment="Center">
                <TextBlock x:Name="CheckMark" Text="&#xE73E;" FontFamily="Segoe MDL2 Assets" FontSize="12" Foreground="White" HorizontalAlignment="Center" VerticalAlignment="Center" Visibility="Hidden"/>
              </Border>
              <ContentPresenter Margin="8,0,0,0" VerticalAlignment="Center" RecognizesAccessKey="True"/>
            </StackPanel>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="CheckFrame" Property="Background" Value="{StaticResource Accent}"/>
                <Setter TargetName="CheckFrame" Property="BorderBrush" Value="{StaticResource Accent}"/>
                <Setter TargetName="CheckMark" Property="Visibility" Value="Visible"/>
              </Trigger>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="CheckFrame" Property="BorderBrush" Value="{StaticResource Accent}"/></Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="CheckFrame" Property="BorderBrush" Value="#202A33"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="CheckContent" Property="Opacity" Value="0.4"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="RadioButton">
      <Setter Property="Margin" Value="0,4,18,4"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <StackPanel x:Name="RadioContent" Orientation="Horizontal">
              <Border x:Name="RadioFrame" Width="18" Height="18" CornerRadius="9" Background="White" BorderBrush="#B9C3CA" BorderThickness="1" VerticalAlignment="Center">
                <Ellipse x:Name="RadioMark" Width="8" Height="8" Fill="White" HorizontalAlignment="Center" VerticalAlignment="Center" Visibility="Hidden"/>
              </Border>
              <ContentPresenter Margin="8,0,0,0" VerticalAlignment="Center" RecognizesAccessKey="True"/>
            </StackPanel>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="RadioFrame" Property="Background" Value="{StaticResource Accent}"/>
                <Setter TargetName="RadioFrame" Property="BorderBrush" Value="{StaticResource Accent}"/>
                <Setter TargetName="RadioMark" Property="Visibility" Value="Visible"/>
              </Trigger>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="RadioFrame" Property="BorderBrush" Value="{StaticResource Accent}"/></Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="RadioFrame" Property="BorderBrush" Value="#202A33"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="RadioContent" Property="Opacity" Value="0.4"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="ProgressBar">
      <Setter Property="Height" Value="6"/>
      <Setter Property="Foreground" Value="{StaticResource Accent}"/>
      <Setter Property="Background" Value="#E0E7EB"/>
      <Setter Property="BorderThickness" Value="0"/>
    </Style>
    <Style TargetType="GridViewColumnHeader">
      <Setter Property="Background" Value="#F1F4F6"/>
      <Setter Property="Foreground" Value="#64717D"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Padding" Value="8,7"/>
      <Setter Property="BorderBrush" Value="#E5E9EC"/>
      <Setter Property="BorderThickness" Value="0,0,0,1"/>
    </Style>
    <Style TargetType="ListViewItem">
      <Setter Property="Padding" Value="6,4"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="HorizontalContentAlignment" Value="Stretch"/>
      <Style.Triggers>
        <Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="#F1F7F7"/></Trigger>
        <Trigger Property="IsSelected" Value="True"><Setter Property="Background" Value="#E7F2F2"/><Setter Property="Foreground" Value="#202A33"/></Trigger>
      </Style.Triggers>
    </Style>
  </Window.Resources>

  <Grid Margin="14">
    <Grid.RowDefinitions>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="*"/>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="*"/>
      <RowDefinition Height="Auto"/>
    </Grid.RowDefinitions>

    <Border Grid.Row="1" Style="{StaticResource Card}">
      <Grid>
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="110"/>
          <ColumnDefinition Width="*"/>
          <ColumnDefinition Width="Auto"/>
        </Grid.ColumnDefinitions>
        <Grid.RowDefinitions>
          <RowDefinition Height="Auto"/>
          <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>
        <TextBlock Grid.Row="0" Grid.Column="0" Text="Source" Style="{StaticResource Label}"/>
        <TextBox   Grid.Row="0" Grid.Column="1" x:Name="TxtSource" Tag="Source folder (searched recursively)"/>
        <Button    Grid.Row="0" Grid.Column="2" x:Name="BtnSource" Content="Browse" Tag="&#xE8B7;" ToolTip="Choose the source folder"/>
        <TextBlock Grid.Row="1" Grid.Column="0" Text="Target" Style="{StaticResource Label}"/>
        <TextBox   Grid.Row="1" Grid.Column="1" x:Name="TxtTarget" Tag="Target folder"/>
        <Button    Grid.Row="1" Grid.Column="2" x:Name="BtnTarget" Content="Browse" Tag="&#xE8B7;" ToolTip="Choose the target folder"/>
      </Grid>
    </Border>

    <ScrollViewer Grid.Row="2" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
      <Grid>
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="*"/>
          <ColumnDefinition Width="10"/>
          <ColumnDefinition Width="*"/>
        </Grid.ColumnDefinitions>

      <Border Grid.Column="0" Style="{StaticResource Card}">
        <StackPanel>
          <TextBlock Text="FILTER" Style="{StaticResource Header}"/>
          <TextBlock Text="All search terms must appear in file name (separated by , or ;)"/>
          <TextBox x:Name="TxtTerm" Tag="e.g. vacation; trip"/>
          <TextBlock Text="File extensions (separated by , or ;)" Margin="0,6,0,0"/>
          <TextBox x:Name="TxtExt" Tag="e.g. .jpg; .pdf; .mkv"/>
          <TextBlock Text="Exclude files containing (separated by , or ;)" Margin="0,6,0,0"/>
          <TextBox x:Name="TxtExclude" Tag="e.g. thumb; backup"/>
        </StackPanel>
      </Border>

      <Border Grid.Column="2" Style="{StaticResource Card}">
        <StackPanel>
          <TextBlock Text="RENAME" Style="{StaticResource Header}"/>
          <CheckBox x:Name="ChkParent" Content="Name file after parent folder"/>
          <TextBlock Text="Remove (separated by , or ;)" Margin="0,4,0,0"/>
          <TextBox x:Name="TxtRemove" Tag="e.g. _final; copy; 2023"/>
          <Grid Margin="0,6,0,0">
            <Grid.ColumnDefinitions>
              <ColumnDefinition Width="*"/>
              <ColumnDefinition Width="10"/>
              <ColumnDefinition Width="*"/>
            </Grid.ColumnDefinitions>
            <StackPanel Grid.Column="0">
              <TextBlock Text="Replace"/>
              <TextBox x:Name="TxtReplace" Tag="e.g. old"/>
            </StackPanel>
            <StackPanel Grid.Column="2">
              <TextBlock Text="With"/>
              <TextBox x:Name="TxtReplaceWith" Tag="e.g. new"/>
            </StackPanel>
          </Grid>
        </StackPanel>
      </Border>
      </Grid>
    </ScrollViewer>

    <Border Grid.Row="3" Style="{StaticResource Card}">
      <WrapPanel>
        <CheckBox x:Name="ChkKeepStructure" Content="Keep folder structure"/>
        <RadioButton x:Name="RbCopy" Content="Copy" GroupName="Mode" IsChecked="True"/>
        <RadioButton x:Name="RbMove" Content="Move" GroupName="Mode"/>
      </WrapPanel>
    </Border>

    <Border Grid.Row="4" Style="{StaticResource Card}">
      <Grid>
        <Grid.RowDefinitions>
          <RowDefinition Height="Auto"/>
          <RowDefinition Height="*"/>
        </Grid.RowDefinitions>
        <DockPanel Grid.Row="0">
          <TextBlock x:Name="TxtCount" DockPanel.Dock="Right" Foreground="#64717D"/>
          <TextBlock Text="PREVIEW" Style="{StaticResource Header}"/>
        </DockPanel>
        <ListView Grid.Row="1" x:Name="LstPreview" BorderThickness="0">
          <ListView.View>
            <GridView>
              <GridViewColumn Header="Source" Width="320" DisplayMemberBinding="{Binding Display}"/>
              <GridViewColumn Header="New name" Width="220" DisplayMemberBinding="{Binding NewName}"/>
              <GridViewColumn Header="Target path" Width="320" DisplayMemberBinding="{Binding Target}"/>
            </GridView>
          </ListView.View>
        </ListView>
      </Grid>
    </Border>

    <Grid Grid.Row="5" Margin="0,4,0,0">
      <Grid.ColumnDefinitions>
        <ColumnDefinition Width="*"/>
        <ColumnDefinition Width="Auto"/>
      </Grid.ColumnDefinitions>
      <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,16,0">
        <TextBlock x:Name="TxtStatus" Foreground="#64717D" Margin="0,0,0,6" TextTrimming="CharacterEllipsis"/>
        <ProgressBar x:Name="Progress" Minimum="0" Maximum="100"/>
      </StackPanel>
      <Button Grid.Column="1" x:Name="BtnRun" Content="Copy" Tag="&#xE8C8;" Style="{StaticResource AccentButton}"/>
    </Grid>
  </Grid>
</Window>
'@

$window = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
$workArea = [Windows.SystemParameters]::WorkArea
$window.MinWidth = [Math]::Min(700, $workArea.Width)
$window.MinHeight = [Math]::Min(600, $workArea.Height)
$window.Width = [Math]::Min(940, $workArea.Width)
$window.Height = [Math]::Min(800, $workArea.Height)
$window.Left = $workArea.Left + ($workArea.Width - $window.Width) / 2
$window.Top = $workArea.Top + ($workArea.Height - $window.Height) / 2
$ui = @{}
foreach ($name in 'TxtSource', 'BtnSource', 'TxtTarget', 'BtnTarget', 'TxtTerm', 'TxtExt', 'TxtExclude', 'ChkParent', 'TxtRemove',
  'TxtReplace', 'TxtReplaceWith', 'ChkKeepStructure', 'RbCopy', 'RbMove', 'TxtCount', 'LstPreview', 'TxtStatus', 'Progress', 'BtnRun') {
    $ui[$name] = $window.FindName($name)
}

$PreviewLimit = 200
$script:CacheKey = $null
$script:Files = @()
$script:Plan = @()

function Get-DefaultDir {
    # $PSScriptRoot is empty inside a ps2exe-compiled exe.
    if ($PSScriptRoot) { return $PSScriptRoot }
    return [AppDomain]::CurrentDomain.BaseDirectory.TrimEnd('\')
}

function Split-List([string]$text) {
    return @($text -split '[,;]' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
}

function Get-Extensions([string]$text) {
    return @(Split-List $text | ForEach-Object { if ($_.StartsWith('.')) { $_ } else { ".$_" } })
}

function Test-ContainsAny([string]$text, [string[]]$terms) {
    foreach ($t in $terms) {
        if ($text.IndexOf($t, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true }
    }
    return $false
}

function Test-ContainsAll([string]$text, [string[]]$terms) {
  foreach ($t in $terms) {
    if ($text.IndexOf($t, [StringComparison]::OrdinalIgnoreCase) -lt 0) { return $false }
  }
  return $true
}

function Get-MatchingFiles([string]$source, [string[]]$terms, [string[]]$extensions, [string[]]$excludeTerms) {
    return @(Get-ChildItem -LiteralPath $source -Recurse -File -ErrorAction SilentlyContinue | Where-Object {
            ($extensions.Count -eq 0 -or $extensions -contains $_.Extension) -and
      (Test-ContainsAll $_.Name $terms) -and
            -not (Test-ContainsAny $_.Name $excludeTerms)
        })
}

function Get-NewBaseName([string]$dirName, [string]$baseName, [bool]$useParent, [string[]]$removeTerms, [string]$replaceText, [string]$replacement) {
    if ($useParent) { $name = $dirName } else { $name = $baseName }
    foreach ($t in $removeTerms) { $name = $name -replace [regex]::Escape($t), '' }
  if ($replaceText) {
    $name = [regex]::Replace($name, [regex]::Escape($replaceText), [System.Text.RegularExpressions.MatchEvaluator]{ $replacement }, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
  }
    foreach ($c in [IO.Path]::GetInvalidFileNameChars()) { $name = $name.Replace([string]$c, '') }
    $name = ($name -replace '([ _\-.])[ _\-.]+', '$1').Trim(' ', '_', '-', '.')
    if (-not $name) { return $baseName }
    return $name
}

function Get-CopyPlan($files, [string]$source, [string]$target, [bool]$useParent, [bool]$keepStructure, [string[]]$removeTerms, [string]$replaceText, [string]$replacement) {
    $used = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($f in $files) {
    $base = Get-NewBaseName $f.Directory.Name $f.BaseName $useParent $removeTerms $replaceText $replacement
        $rel = $f.DirectoryName.Substring($source.Length).TrimStart('\')
        $dir = $target
        if ($keepStructure) { $dir = [IO.Path]::Combine($target, $rel) }
        $name = $base + $f.Extension
        $n = 2
        # Parent-folder naming gives every file in a folder the same name; number them instead of overwriting.
        while (-not $used.Add([IO.Path]::Combine($dir, $name))) {
            $name = "$base ($n)$($f.Extension)"
            $n++
        }
        [pscustomobject]@{
            Source  = $f.FullName
            Display = [IO.Path]::Combine($rel, $f.Name)
            NewName = $name
            Target  = [IO.Path]::Combine($dir, $name)
        }
    }
}

function Get-NormalizedPath([string]$path) {
    return [IO.Path]::GetFullPath($path.Trim()).TrimEnd('\')
}

function Update-Preview {
    $useParent = [bool]$ui.ChkParent.IsChecked
    $removeTerms = Split-List $ui.TxtRemove.Text
    $terms = Split-List $ui.TxtTerm.Text
    $extensions = Get-Extensions $ui.TxtExt.Text
    $excludeTerms = Split-List $ui.TxtExclude.Text
    $sourceText = $ui.TxtSource.Text.Trim()

    $script:Plan = @()
    $ui.LstPreview.ItemsSource = $null
    $ui.TxtCount.Text = ''

    if (-not $sourceText -or -not (Test-Path -LiteralPath $sourceText -PathType Container)) {
        $ui.TxtStatus.Text = 'Source folder does not exist.'
    }
    elseif ($terms.Count -eq 0 -and $extensions.Count -eq 0) {
        $ui.TxtStatus.Text = 'Enter a search term and/or file extension.'
    }
    else {
        $source = Get-NormalizedPath $sourceText
        $target = ''
        if ($ui.TxtTarget.Text.Trim()) { $target = Get-NormalizedPath $ui.TxtTarget.Text }
        $key = "$source|$($terms -join ',')|$($extensions -join ',')|$($excludeTerms -join ',')"
        if ($key -ne $script:CacheKey) {
            $script:Files = Get-MatchingFiles $source $terms $extensions $excludeTerms
            $script:CacheKey = $key
        }
        $script:Plan = @(Get-CopyPlan $script:Files $source $target $useParent ([bool]$ui.ChkKeepStructure.IsChecked) $removeTerms $ui.TxtReplace.Text $ui.TxtReplaceWith.Text)
        $ui.LstPreview.ItemsSource = @($script:Plan | Select-Object -First $PreviewLimit)
        $count = "$($script:Plan.Count) matches"
        if ($script:Plan.Count -gt $PreviewLimit) { $count += " (first $PreviewLimit shown)" }
        $ui.TxtCount.Text = $count
        $ui.TxtStatus.Text = 'Ready.'
    }
    $ui.Progress.Value = 0
}

function Select-Folder([string]$initial) {
  $owner = New-Object System.Windows.Interop.WindowInteropHelper $window
  $selected = [FileCopyFolderPicker]::Show($owner.Handle, $initial)
  if ($selected) { return $selected }
  return $initial
}

function Invoke-DoEvents {
    $window.Dispatcher.Invoke([Action] {}, [System.Windows.Threading.DispatcherPriority]::Background)
}

function Show-Message([string]$text, [string]$icon) {
    [System.Windows.MessageBox]::Show($window, $text, 'File Search & Copy', 'OK', $icon) | Out-Null
}

$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(300)
$timer.Add_Tick({ $timer.Stop(); Update-Preview })
$schedulePreview = { $timer.Stop(); $timer.Start() }

foreach ($name in 'TxtSource', 'TxtTarget', 'TxtTerm', 'TxtExt', 'TxtExclude', 'TxtRemove', 'TxtReplace', 'TxtReplaceWith') { $ui[$name].Add_TextChanged($schedulePreview) }
foreach ($name in 'ChkParent', 'ChkKeepStructure') { $ui[$name].Add_Click($schedulePreview) }

$ui.BtnSource.Add_Click({ $ui.TxtSource.Text = Select-Folder $ui.TxtSource.Text })
$ui.BtnTarget.Add_Click({ $ui.TxtTarget.Text = Select-Folder $ui.TxtTarget.Text })
$ui.RbMove.Add_Checked({ $ui.BtnRun.Content = 'Move'; $ui.BtnRun.Tag = [string][char]0xE8DE })
$ui.RbCopy.Add_Checked({ $ui.BtnRun.Content = 'Copy'; $ui.BtnRun.Tag = [string][char]0xE8C8 })

$ui.BtnRun.Add_Click({
        $timer.Stop()
        $script:CacheKey = $null
        Update-Preview

        $sourceText = $ui.TxtSource.Text.Trim()
        $targetText = $ui.TxtTarget.Text.Trim()
        if (-not $sourceText -or -not (Test-Path -LiteralPath $sourceText -PathType Container)) { Show-Message 'Source folder does not exist.' 'Warning'; return }
        if (-not $targetText) { Show-Message 'Please enter a target folder.' 'Warning'; return }
        if ((Split-List $ui.TxtTerm.Text).Count -eq 0 -and (Get-Extensions $ui.TxtExt.Text).Count -eq 0) { Show-Message 'Enter a search term and/or file extension.' 'Warning'; return }

        if ($script:Plan.Count -eq 0) { Show-Message 'No matching files found.' 'Information'; return }

        $move = [bool]$ui.RbMove.IsChecked
        $done = 0
        $replaced = 0
        $skipped = 0
        $errors = New-Object System.Collections.Generic.List[string]
        $total = $script:Plan.Count
        $sources = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        foreach ($p in $script:Plan) { [void]$sources.Add($p.Source) }
        $ui.BtnRun.IsEnabled = $false

        for ($i = 0; $i -lt $total; $i++) {
            $p = $script:Plan[$i]
            try {
                if ([string]::Equals($p.Source, $p.Target, [StringComparison]::OrdinalIgnoreCase)) {
                    $skipped++
                    continue
                }
                # With target inside source, a new name could hit another file that is still to be processed.
                if ($sources.Contains($p.Target)) { throw 'Target name is another matched source file.' }
                [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($p.Target))
                $renameInPlace = $move -and [string]::Equals(
                  [IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($p.Source)),
                  [IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($p.Target)),
                  [StringComparison]::OrdinalIgnoreCase)
                if ($renameInPlace -and (Test-Path -LiteralPath $p.Target)) {
                  $skipped++
                  throw 'Target already exists; rename skipped.'
                }
                if (Test-Path -LiteralPath $p.Target) { $replaced++ }
                if ($renameInPlace) { [IO.File]::Move($p.Source, $p.Target) }
                elseif ($move) { Move-Item -LiteralPath $p.Source -Destination $p.Target -Force -ErrorAction Stop }
                else { Copy-Item -LiteralPath $p.Source -Destination $p.Target -Force -ErrorAction Stop }
                $done++
            }
            catch {
                $errors.Add("$($p.Display): $($_.Exception.Message)")
            }
            finally {
                $ui.Progress.Value = ($i + 1) * 100 / $total
                $ui.TxtStatus.Text = "$($i + 1) / $total  $($p.Display)"
                Invoke-DoEvents
            }
        }

        $ui.BtnRun.IsEnabled = $true
        if ($move) { $verb = 'moved' } else { $verb = 'copied' }
        $summary = "$done files $verb, $replaced of them replaced.`n$skipped files skipped (unchanged or conflicting).`n$($errors.Count) errors."
        if ($errors.Count -gt 0) { $summary += "`n`n" + (($errors | Select-Object -First 10) -join "`n") }
        $icon = 'Information'
        if ($errors.Count -gt 0) { $icon = 'Warning' }
        Show-Message $summary $icon

        $script:CacheKey = $null
        Update-Preview
        $ui.Progress.Value = 100
        $ui.TxtStatus.Text = "Done: $done $verb, $replaced replaced, $skipped skipped, $($errors.Count) errors."
    })

$ui.TxtSource.Text = Get-DefaultDir
$ui.TxtTarget.Text = Get-DefaultDir
Update-Preview
[void]$window.ShowDialog()
