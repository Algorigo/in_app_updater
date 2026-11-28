#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint in_app_updater.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
  s.name             = 'in_app_updater'
  s.version          = '2.0.0'
  s.summary          = 'Checks the store for a newer app version and starts the update.'
  s.description      = <<-DESC
Checks the App Store for a newer version and opens the store page so the user can update.
                       DESC
  s.homepage         = 'https://github.com/Algorigo/in_app_updater'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Algorigo' => 'https://github.com/Algorigo' }
  s.source           = { :path => '.' }
  s.source_files = 'in_app_updater/Sources/in_app_updater/**/*.swift'
  s.resource_bundles = { 'in_app_updater_privacy' => ['in_app_updater/Sources/in_app_updater/PrivacyInfo.xcprivacy'] }
  s.dependency 'Flutter'
  s.frameworks = 'StoreKit'
  s.platform = :ios, '15.0'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'
end
