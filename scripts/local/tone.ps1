# Internal helper. The caller supplies a private temporary directory with generated PCM.
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$root = (Get-Location).Path
if(!((Test-Path -LiteralPath 'tone.wav') -and (Test-Path -LiteralPath 'tone.m4a'))) { throw 'Fixture missing' }
$null=[Windows.Storage.StorageFile,Windows.Storage,ContentType=WindowsRuntime]
$null=[Windows.Media.Transcoding.MediaTranscoder,Windows.Media.Transcoding,ContentType=WindowsRuntime]
$null=[Windows.Media.MediaProperties.MediaEncodingProfile,Windows.Media.MediaProperties,ContentType=WindowsRuntime]
$method = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {$_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation' + [char]96 + '1'} | Select-Object -First 1
function Resolve-LocalMediaFixture([object]$op,[type]$type){
  $job = $method.MakeGenericMethod($type).Invoke($null,@($op))
  $job.Wait()
  $job.Result
}
$source = Resolve-LocalMediaFixture ([Windows.Storage.StorageFile]::GetFileFromPathAsync((Join-Path $root 'tone.wav'))) ([Windows.Storage.StorageFile])
$target = Resolve-LocalMediaFixture ([Windows.Storage.StorageFile]::GetFileFromPathAsync((Join-Path $root 'tone.m4a'))) ([Windows.Storage.StorageFile])
$profile=[Windows.Media.MediaProperties.MediaEncodingProfile]::CreateM4a([Windows.Media.MediaProperties.AudioEncodingQuality]::Medium)
$profile.Audio.ChannelCount=1
$profile.Audio.Bitrate=96000
$codec=New-Object Windows.Media.Transcoding.MediaTranscoder
$prepared=Resolve-LocalMediaFixture ($codec.PrepareFileTranscodeAsync($source,$target,$profile)) ([Windows.Media.Transcoding.PrepareTranscodeResult])
if(!$prepared.CanTranscode){throw $prepared.FailureReason}
$runMethod=[System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {$_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncActionWithProgress' + [char]96 + '1'} | Select-Object -First 1
$job=$runMethod.MakeGenericMethod([double]).Invoke($null,@($prepared.TranscodeAsync()))
$job.Wait()
(Get-Item (Join-Path $root 'tone.m4a')).Length
