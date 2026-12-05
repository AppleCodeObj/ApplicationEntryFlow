Pod::Spec.new do |s|
  s.name = 'ApplicationEntryFlow'
  s.version = '1.0.0'
  s.summary = 'Launch, login fallback, and WebKit entry flow.'
  s.homepage = 'https://github.com/AppleCodeObj/ApplicationEntryFlow'
  s.authors = { 'SDK Maintainers' => 'sdk@example.com' }
  s.license = { :type => 'Proprietary' }
  s.source = { :git => 'https://github.com/AppleCodeObj/ApplicationEntryFlow.git', :tag => s.version.to_s }
  s.ios.deployment_target = '16.0'
  s.swift_version = '5.9'
  s.static_framework = true
  s.source_files = 'Sources/ApplicationEntryFlow/**/*.swift'
  s.frameworks = 'UIKit', 'WebKit'
end
