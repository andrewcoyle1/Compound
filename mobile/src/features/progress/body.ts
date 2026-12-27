/** Tape measurements and the ratios between them (`body_metrics.dart`). */
import type { BodyRatioKind } from '@maths';

import type { MessageKey } from '@/l10n';
import type { BodyMeasurement } from '@/models/user';

/** Where the tape goes: the document's field for it. */
export type Site = Extract<keyof BodyMeasurement, `${string}Circumference`>;

export const siteName: Record<Site, MessageKey> = {
  neckCircumference: 'measurementNeck',
  shoulderCircumference: 'measurementShoulders',
  bustCircumference: 'measurementBust',
  chestCircumference: 'measurementChest',
  waistCircumference: 'measurementWaist',
  hipCircumference: 'measurementHips',
  leftBicepCircumference: 'measurementLeftBicep',
  rightBicepCircumference: 'measurementRightBicep',
  leftForearmCircumference: 'measurementLeftForearm',
  rightForearmCircumference: 'measurementRightForearm',
  leftWristCircumference: 'measurementLeftWrist',
  rightWristCircumference: 'measurementRightWrist',
  leftThighCircumference: 'measurementLeftThigh',
  rightThighCircumference: 'measurementRightThigh',
  leftCalfCircumference: 'measurementLeftCalf',
  rightCalfCircumference: 'measurementRightCalf',
  leftAnkleCircumference: 'measurementLeftAnkle',
  rightAnkleCircumference: 'measurementRightAnkle',
};

export const siteGroups: { title: MessageKey; sites: Site[] }[] = [
  {
    title: 'bodyMetricsUpperBody',
    sites: ['neckCircumference', 'shoulderCircumference', 'bustCircumference', 'chestCircumference', 'waistCircumference', 'hipCircumference'],
  },
  {
    title: 'bodyMetricsArms',
    sites: [
      'leftBicepCircumference', 'rightBicepCircumference', 'leftForearmCircumference', 'rightForearmCircumference', 'leftWristCircumference', 'rightWristCircumference',
    ],
  },
  {
    title: 'bodyMetricsLegs',
    sites: ['leftThighCircumference', 'rightThighCircumference', 'leftCalfCircumference', 'rightCalfCircumference', 'leftAnkleCircumference', 'rightAnkleCircumference'],
  },
];

export const ratios: readonly BodyRatioKind[] = ['waistToHeight', 'waistToHip'];
export const ratioName: Record<BodyRatioKind, MessageKey> = { waistToHeight: 'bodyRatioWaistToHeight', waistToHip: 'bodyRatioWaistToHip' };
