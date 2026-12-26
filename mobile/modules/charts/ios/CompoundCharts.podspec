Pod::Spec.new do |s|
  s.name           = 'CompoundCharts'
  s.version        = '1.0.0'
  s.summary        = 'QuickCharts, as views for Expo UI.'
  s.author         = 'Andrew Coyle'
  s.homepage       = 'https://github.com/andrewcoyle1/Compound'
  s.license        = 'UNLICENSED'
  s.platforms      = { :ios => '18.0' }
  s.swift_version  = '5.9'
  s.source         = { git: 'https://github.com/andrewcoyle1/Compound.git' }
  s.static_framework = true

  s.dependency 'ExpoModulesCore'
  s.dependency 'ExpoUI'
  spm_dependency(
    s,
    url: 'https://github.com/andrewcoyle1/QuickCharts',
    requirement: { kind: 'exactVersion', version: '0.7.0' },
    products: ['QuickCharts']
  )

  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
  s.source_files = '**/*.swift'
end
