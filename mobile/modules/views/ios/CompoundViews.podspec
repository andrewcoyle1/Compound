Pod::Spec.new do |s|
  s.name           = 'CompoundViews'
  s.version        = '1.0.0'
  s.summary        = 'SwiftUI views Expo UI has no equivalent for.'
  s.author         = 'Andrew Coyle'
  s.homepage       = 'https://github.com/andrewcoyle1/Compound'
  s.license        = 'UNLICENSED'
  s.platforms      = { :ios => '18.0' }
  s.swift_version  = '5.9'
  s.source         = { git: 'https://github.com/andrewcoyle1/Compound.git' }
  s.static_framework = true

  s.dependency 'ExpoModulesCore'
  s.dependency 'ExpoUI'

  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
  s.source_files = '**/*.swift'
  s.resource_bundles = { 'CompoundViewsSounds' => ['sounds/*.wav'], 'CompoundViewsImages' => ['images/*.png'] }
end
