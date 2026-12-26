const { getDefaultConfig } = require('expo/metro-config');
const path = require('node:path');

const config = getDefaultConfig(__dirname);
// Data shared with the Flutter app and the functions is read from where it lives, never copied.
config.watchFolders = [...config.watchFolders, path.join(__dirname, '../contracts')];

module.exports = config;
