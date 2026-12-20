Pod::Spec.new do |s|
  s.name             = 'UskociDictation'
  s.version          = '1.0.0'
  s.summary          = 'On-device dictation for USKOČI'
  s.author           = 'USKOČI'
  s.homepage         = 'https://uskoci.rs'
  s.license          = { :type => 'Proprietary' }
  # Expo autolinks this development pod by local path.
  s.source           = { :git => '' }
  s.platforms        = { :ios => '16.4' }
  s.swift_version    = '5.9'
  s.static_framework = true
  s.source_files     = '**/*.swift'
  s.frameworks       = 'AVFoundation', 'Speech', 'UIKit'
  s.dependency 'ExpoModulesCore'
end
