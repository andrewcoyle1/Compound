const { getDefaultConfig } = require('expo/metro-config');
const path = require('node:path');

const config = getDefaultConfig(__dirname);
// Data and maths shared with the Flutter app and the functions is read from where it lives, never copied.
config.watchFolders = [...config.watchFolders, path.join(__dirname, '../contracts'), path.join(__dirname, '../maths/src')];
// The maths has no packages of its own, but its compiled code needs Babel's helpers from here.
config.resolver.nodeModulesPaths = [path.join(__dirname, 'node_modules')];

module.exports = config;
