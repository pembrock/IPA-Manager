param(
 [string]$Wix = "$PSScriptRoot/../artifacts/tools/wix.exe",
 [string]$PublishDirectory = "$PSScriptRoot/../artifacts/publish"
)
$ErrorActionPreference='Stop'
$root=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$payload=(Resolve-Path -LiteralPath $PublishDirectory).Path
function Escape([string]$text){[Security.SecurityElement]::Escape($text)}
function Identifier([string]$text){'f'+[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text))).Substring(0,24)}
$builder=[Text.StringBuilder]::new()
[void]$builder.AppendLine('<Wix xmlns="http://wixtoolset.org/schemas/v4/wxs" xmlns:ui="http://wixtoolset.org/schemas/v4/wxs/ui"><Package Name="IPA Manager" Manufacturer="pembrock" Version="0.2.0.1" UpgradeCode="6DA22B1B-054A-44BF-912E-667CC4F6B628" Scope="perUser" InstallerVersion="500"><MajorUpgrade AllowSameVersionUpgrades="yes" DowngradeErrorMessage="A newer IPA Manager is already installed."/><MediaTemplate EmbedCab="yes" CompressionLevel="high"/><Icon Id="AppIcon" SourceFile="src/IPA_Manager.Windows/Assets/AppArchive.ico"/><Property Id="ARPPRODUCTICON" Value="AppIcon"/><Property Id="PREVIOUSINSTALLFOLDER" Secure="yes"><RegistrySearch Id="ReadInstallFolder" Root="HKCU" Key="Software\pembrock\IPA Manager\Installer" Name="InstallFolder" Type="raw" Bitness="always64"/></Property><SetProperty Id="INSTALLFOLDER" Value="[PREVIOUSINSTALLFOLDER]" After="AppSearch" Sequence="both" Condition="PREVIOUSINSTALLFOLDER AND NOT INSTALLFOLDER"/><SetProperty Id="ARPINSTALLLOCATION" Value="[INSTALLFOLDER]" After="CostFinalize" Sequence="execute"/><StandardDirectory Id="LocalAppDataFolder"><Directory Id="ProgramsFolder" Name="Programs"><Directory Id="INSTALLFOLDER" Name="IPA Manager Windows"/></Directory></StandardDirectory><StandardDirectory Id="ProgramMenuFolder"/><Feature Id="Main" Title="IPA Manager" Level="1"><ComponentGroupRef Id="Payload"/></Feature><ui:WixUI Id="WixUI_InstallDir" InstallDirectory="INSTALLFOLDER"/><WixVariable Id="WixUILicenseRtf" Value="installer/License.rtf"/></Package><Fragment>')
$directories=@{''='INSTALLFOLDER'}
foreach($directory in Get-ChildItem -LiteralPath $payload -Directory -Recurse | Sort-Object {$_.FullName.Length}){
 $relative=[IO.Path]::GetRelativePath($payload,$directory.FullName)
 $parent=[IO.Path]::GetDirectoryName($relative)
 $id=Identifier ('dir/'+$relative)
 $directories[$relative]=$id
 [void]$builder.AppendLine('<DirectoryRef Id="'+$directories[$parent]+'"><Directory Id="'+$id+'" Name="'+(Escape $directory.Name)+'"/></DirectoryRef>')
}
$components=@()
foreach($file in Get-ChildItem -LiteralPath $payload -File -Recurse){
 $relative=[IO.Path]::GetRelativePath($payload,$file.FullName)
 $parent=[IO.Path]::GetDirectoryName($relative)
 $id=Identifier $relative
 $components+=$id
 $guid=[guid]::new([byte[]]([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes("IPA Manager/"+$relative.ToLowerInvariant())))[0..15])
 [void]$builder.AppendLine('<DirectoryRef Id="'+$directories[$parent]+'"><Component Id="'+$id+'" Guid="'+$guid+'" Bitness="always64"><RegistryValue Root="HKCU" Key="Software\pembrock\IPA Manager\Installer" Name="'+$id+'" Type="integer" Value="1" KeyPath="yes"/><File Id="'+$id+'file" Source="'+(Escape $file.FullName)+'" Name="'+(Escape $file.Name)+'">')
 if($relative -eq 'IPA Manager.exe'){[void]$builder.AppendLine('<Shortcut Id="StartMenu" Directory="ProgramMenuFolder" Name="IPA Manager" Advertise="no" WorkingDirectory="INSTALLFOLDER" Icon="AppIcon"/>')}
 [void]$builder.AppendLine('</File>')
 if($relative -eq 'IPA Manager.exe'){
  [void]$builder.AppendLine('<RegistryValue Root="HKCU" Key="Software\pembrock\IPA Manager\Installer" Name="InstallFolder" Type="string" Value="[INSTALLFOLDER]"/>')
 }
 [void]$builder.AppendLine('</Component></DirectoryRef>')
}
[void]$builder.AppendLine('<ComponentGroup Id="Payload">')
foreach($id in $components){[void]$builder.AppendLine('<ComponentRef Id="'+$id+'"/>')}
[void]$builder.AppendLine('</ComponentGroup></Fragment></Wix>')
$source=Join-Path $root 'artifacts/Installer.wxs'
[IO.File]::WriteAllText($source,$builder.ToString())
Push-Location $root
try{& $Wix build $source -arch x64 -ext WixToolset.UI.wixext -o artifacts/IPA-Manager-0.2.0-R1-win-x64.msi; if($LASTEXITCODE -ne 0){throw 'WiX build failed'}}finally{Pop-Location}
