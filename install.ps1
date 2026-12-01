$ErrorActionPreference = "Stop"

Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "TaskbarDa" -Value 0 -Type DWord -Force
Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Search" -Name "SearchboxTaskbarMode" -Value 1 -Type DWord -Force
Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "HideFileExt" -Value 0 -Type DWord -Force
Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "Hidden" -Value 1 -Type DWord -Force
Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" -Name "AppsUseLightTheme" -Value 0 -Type DWord -Force
Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" -Name "SystemUsesLightTheme" -Value 0 -Type DWord -Force

# Get the directory where this script is located
$DIR = Split-Path -Parent $MyInvocation.MyCommand.Path

# Install packages via winget
Write-Host "Installing packages via winget..." -ForegroundColor Yellow
Write-Host "This may take several minutes..." -ForegroundColor Gray

$packages = @(
    @{Id="Git.Git"; Name="Git"},
    @{Id="GitHub.cli"; Name="GitHub CLI"},
    @{Id="Neovim.Neovim"; Name="Neovim"},
    @{Id="Starship.Starship"; Name="Starship"},
    @{Id="BurntSushi.ripgrep.MSVC"; Name="ripgrep"},
    @{Id="Rustlang.Rustup"; Name="Rustup"},
    @{Id="sharkdp.fd"; Name="fd"},
    @{Id="sharkdp.bat"; Name="bat"},
    @{Id="junegunn.fzf"; Name="fzf"},
    @{Id="ajeetdsouza.zoxide"; Name="zoxide"},
    @{Id="eza-community.eza"; Name="eza"},
    @{Id="jqlang.jq"; Name="jq"},
    @{Id="Fastfetch-cli.Fastfetch"; Name="fastfetch"},
    @{Id="dandavison.delta"; Name="git-delta"},
    @{Id="sxyazi.yazi"; Name="yazi"},
    @{Id="tldr-pages.tlrc"; Name="tldr"},
    @{Id="Gyan.FFmpeg"; Name="ffmpeg"},
    @{Id="RazrFalcon.resvg"; Name="resvg"},
    @{Id="DEVCOM.InconsolataNerdFont"; Name="Inconsolata Nerd Font"}
)

foreach ($package in $packages) {
    Write-Host "  Installing $($package.Name)..." -ForegroundColor Gray
    try {
        winget install --id $package.Id --silent --accept-source-agreements --accept-package-agreements 2>$null | Out-Null
        Write-Host "    ✓ $($package.Name) installed" -ForegroundColor Green
    }
    catch {
        Write-Host "    ⚠ Failed to install $($package.Name): $($_.Exception.Message)" -ForegroundColor Red
    }
}

New-Item -ItemType Directory -Force -Path "$env:USERPROFILE\.config" | Out-Null

$nvimConfigPath = "$env:LOCALAPPDATA\nvim"
New-Item -ItemType Directory -Force -Path "$nvimConfigPath" | Out-Null
if (Test-Path $nvimConfigPath) {
    Remove-Item -Recurse -Force $nvimConfigPath
}
New-Item -ItemType SymbolicLink -Path $nvimConfigPath -Target "$DIR\nvim" -Force | Out-Null

# Set up PowerShell profile
$psProfilePath = "$PROFILE"
if (Test-Path $psProfilePath) {
    Remove-Item -Force $psProfilePath
}
New-Item -ItemType SymbolicLink -Path $psProfilePath -Target "$DIR\Microsoft.PowerShell_profile.ps1" -Force | Out-Null

$gitConfigPath = "$env:USERPROFILE\.gitconfig"
if (Test-Path $gitConfigPath) {
    Remove-Item -Force $gitConfigPath
}
New-Item -ItemType SymbolicLink -Path $gitConfigPath -Target "$DIR\.gitconfig" -Force | Out-Null

$gitIgnorePath = "$env:USERPROFILE\.gitignore_global"
if (Test-Path $gitIgnorePath) {
    Remove-Item -Force $gitIgnorePath
}
New-Item -ItemType SymbolicLink -Path $gitIgnorePath -Target "$DIR\.gitignore_global" -Force | Out-Null

# Set up Starship configuration
$starshipConfigPath = "$env:USERPROFILE\.config\starship.toml"
if (Test-Path $starshipConfigPath) {
    Remove-Item -Force $starshipConfigPath
}
New-Item -ItemType SymbolicLink -Path $starshipConfigPath -Target "$DIR\starship.toml" -Force | Out-Null

# Merge Windows Terminal settings
$wtSettingsPath = "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
$wtCustomSettingsPath = "$DIR\windows-terminal-settings.json"
if (Test-Path $wtCustomSettingsPath) {
    function Merge-Json ($target, $source) {
        foreach ($prop in $source.PSObject.Properties) {
            if ($target.PSObject.Properties[$prop.Name] -and $target.$($prop.Name) -is [PSCustomObject] -and $prop.Value -is [PSCustomObject]) {
                Merge-Json $target.$($prop.Name) $prop.Value
            }
            else {
                $target | Add-Member -MemberType NoteProperty -Name $prop.Name -Value $prop.Value -Force
            }
        }
    }

    $wtSource = Get-Content -Raw -Path $wtCustomSettingsPath | ConvertFrom-Json
    if (Test-Path $wtSettingsPath) {
        $wtTarget = Get-Content -Raw -Path $wtSettingsPath | ConvertFrom-Json
        Merge-Json $wtTarget $wtSource
    }
    else {
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $wtSettingsPath) | Out-Null
        $wtTarget = $wtSource
    }
    $wtTarget | ConvertTo-Json -Depth 100 | Set-Content -Path $wtSettingsPath -Encoding UTF8
}

Install-Module -Name Terminal-Icons -Scope CurrentUser -Force -SkipPublisherCheck

$latestRelease = Invoke-RestMethod -Uri "https://api.github.com/repos/ryanoasis/nerd-fonts/releases/latest"
$version = $latestRelease.tag_name
$url = "https://github.com/ryanoasis/nerd-fonts/releases/download/$version/Inconsolata.zip"
$tempZip = "$env:TEMP\Inconsolata.zip"
$extractDir = "$env:TEMP\Inconsolata"
Invoke-WebRequest -Uri $url -OutFile $tempZip
Expand-Archive -Path $tempZip -DestinationPath $extractDir -Force
$fontInstallDir = "$env:LOCALAPPDATA\Microsoft\Windows\Fonts"
New-Item $fontInstallDir -ItemType Directory -ErrorAction SilentlyContinue | Out-Null
$acl = Get-Acl $fontInstallDir
$acl.SetAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule([System.Security.Principal.SecurityIdentifier]::new("S-1-15-2-1"), "ReadAndExecute", "ContainerInherit,ObjectInherit", "None", "Allow")))
$acl.SetAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule([System.Security.Principal.SecurityIdentifier]::new("S-1-15-2-2"), "ReadAndExecute", "ContainerInherit,ObjectInherit", "None", "Allow")))
Set-Acl -AclObject $acl $fontInstallDir
$registryKey = "HKCU:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts"
Get-ChildItem $extractDir -Filter '*NerdFont-*' | ForEach-Object {
    $fontName = $_.Name.Replace($_.Extension, ' (TrueType)')
    $fontPath = "$fontInstallDir\$($_.Name)"
    New-ItemProperty -Path $registryKey -Name $fontName -Value $fontPath -Force | Out-Null
    Copy-Item -LiteralPath $_.FullName -Destination $fontInstallDir
}
Remove-Item $tempZip, $extractDir -Recurse -Force
