Pod::Spec.new do |s|
  s.name             = 'video_frames'
  s.version          = '0.1.0'
  s.summary          = 'Presne snimky z videa pres AVFoundation.'
  s.homepage         = 'https://github.com/Berwiin/MLAB'
  s.license          = { :type => 'MIT' }
  s.author           = { 'MLAB' => 'mlab@local' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.ios.dependency 'Flutter'
  s.osx.dependency 'FlutterMacOS'
  s.ios.deployment_target = '13.0'
  s.osx.deployment_target = '10.15'
  s.swift_version    = '5.0'
  s.frameworks       = 'AVFoundation', 'CoreGraphics'
end
