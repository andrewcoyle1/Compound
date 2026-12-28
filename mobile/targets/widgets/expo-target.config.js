/** The Live Activity and the Home Screen widgets, under the ids the older apps' extension has. @type {import('@bacons/apple-targets/app.plugin').Config} */
module.exports = {
  type: 'widget',
  name: 'WorkoutSessionActivity',
  displayName: 'Compound',
  bundleIdentifier: '.WorkoutSessionActivity',
  deploymentTarget: '18.0',
  frameworks: ['ActivityKit', 'AppIntents'],
  entitlements: { 'com.apple.security.application-groups': ['group.com.compound.app'] },
};
