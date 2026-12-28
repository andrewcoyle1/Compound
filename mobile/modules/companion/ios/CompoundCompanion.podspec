Pod::Spec.new do |s|
  s.name           = 'CompoundCompanion'
  s.version        = '1.0.0'
  s.summary        = 'The Live Activity, the Home Screen widgets and Siri, as JavaScript reaches them.'
  s.author         = 'Andrew Coyle'
  s.homepage       = 'https://github.com/andrewcoyle1/Compound'
  s.license        = 'UNLICENSED'
  s.platforms      = { :ios => '18.0' }
  s.swift_version  = '5.9'
  s.source         = { git: 'https://github.com/andrewcoyle1/Compound.git' }
  s.static_framework = true

  s.dependency 'ExpoModulesCore'

  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
  s.source_files = '**/*.swift'
end
