const { copyFileSync, mkdirSync, readFileSync, readdirSync } = require('node:fs');
const path = require('node:path');

const { IOSConfig, withXcodeProject } = require('expo/config-plugins');

const sources = path.join(__dirname, '../targets/app');
/** What is said to Siri in Spanish. The rest of the Spanish is in locales/es.json, which has no place for these. */
const spanishPhrases = 'es.lproj/AppShortcuts.strings';

const { XcodeUtils: Xcodeproj, XcodeProjectFile } = IOSConfig;

/** Runs after the sources are added, as the first of these to be given is the last to run. */
const withSpanish = (config) =>
  withXcodeProject(config, (config) => {
    const { modResults: project, modRequest } = config;
    const groupName = `${modRequest.projectName}/Supporting/es.lproj`;
    const file = path.join(modRequest.platformProjectRoot, modRequest.projectName, 'Supporting', spanishPhrases);
    mkdirSync(path.dirname(file), { recursive: true });
    copyFileSync(path.join(sources, spanishPhrases), file);
    Xcodeproj.ensureGroupRecursively(project, groupName);
    Xcodeproj.addResourceFileToGroup({ filepath: spanishPhrases, groupName, project, isBuildFile: true });
    project.addKnownRegion('es');
    // A file added has fields with no value, which would be written as the word `undefined` and read as its type.
    for (const file of Object.values(project.pbxFileReferenceSection())) {
      for (const field of Object.keys(file)) if (file[field] === undefined) delete file[field];
    }
    return config;
  });

/**
 * Compiles targets/app into the app itself, and not into a pod: the system reads App Intents from there, and
 * ActivityKit knows an activity by a type the app shares with its widget extension.
 */
module.exports = (config) =>
  readdirSync(sources)
    .filter((file) => file.endsWith('.swift'))
    .reduce(
      (next, filePath) =>
        XcodeProjectFile.withBuildSourceFile(next, { filePath, contents: readFileSync(path.join(sources, filePath), 'utf8'), overwrite: true }),
      withSpanish(config),
    );
