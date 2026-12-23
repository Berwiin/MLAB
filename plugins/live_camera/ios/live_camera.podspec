Pod::Spec.new do |s|
  s.name             = 'live_camera'
  s.version          = '0.1.0'
  s.summary          = 'Fotak pro MLAB pres AVFoundation.'
  s.homepage         = 'https://github.com/Berwiin/MLAB'
  s.license          = { :type => 'MIT' }
  s.author           = { 'MLAB' => 'mlab@local' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.dependency 'Flutter'
  s.platform         = :ios, '13.0'
  s.swift_version    = '5.0'
  s.frameworks       = 'AVFoundation', 'Accelerate', 'CoreMotion', 'UIKit'
end
