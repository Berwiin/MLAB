Pod::Spec.new do |s|
  s.name             = 'subject_mask'
  s.version          = '0.1.0'
  s.summary          = 'Maska hlavniho objektu pres Apple Vision.'
  s.homepage         = 'https://github.com/Berwiin'
  s.license          = { :type => 'MIT' }
  s.author           = { 'Dithr' => 'dithr@local' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.dependency 'Flutter'
  s.platform         = :ios, '13.0'
  s.swift_version    = '5.0'
  s.frameworks       = 'Vision', 'CoreImage'
end
