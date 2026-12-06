Pod::Spec.new do |s|
  s.name             = 'ezkey_keystore'
  s.version          = '0.1.0'
  s.summary          = 'EC P-256 signing keys for EzKey device keys, in the Secure Enclave.'
  s.homepage         = 'https://github.com/mgagp/openauthenticator'
  s.license          = { :type => 'MIT' }
  s.author           = { 'EzKey' => 'noreply@example.invalid' }
  s.source           = { :path => '.' }
  s.source_files     = 'ezkey_keystore/Sources/ezkey_keystore/**/*.swift'
  s.ios.dependency   'Flutter'
  s.osx.dependency   'FlutterMacOS'
  s.ios.deployment_target = '13.0'
  s.osx.deployment_target = '10.15'
  s.swift_version    = '5.0'
end
