#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint hexhaven_nearby.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
  s.name             = 'hexhaven_nearby'
  s.version          = '0.0.1'
  s.summary          = 'Offline nearby multiplayer via MultipeerConnectivity.'
  s.description      = <<-DESC
Offline nearby multiplayer via MultipeerConnectivity.
                       DESC
  s.homepage         = 'http://example.com'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Your Company' => 'email@example.com' }
  s.source           = { :path => '.' }
  s.source_files = 'hexhaven_nearby/Sources/hexhaven_nearby/**/*'
  s.dependency 'Flutter'
  s.frameworks = 'MultipeerConnectivity'
  s.platform = :ios, '15.0'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'

  # If your plugin requires a privacy manifest, for example if it uses any
  # required reason APIs, update the PrivacyInfo.xcprivacy file to describe your
  # plugin's privacy impact, and then uncomment this line. For more information,
  # see https://developer.apple.com/documentation/bundleresources/privacy_manifest_files
  # s.resource_bundles = {'hexhaven_nearby_privacy' => ['hexhaven_nearby/Sources/hexhaven_nearby/PrivacyInfo.xcprivacy']}
end
