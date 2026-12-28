import { Host, Section, Text } from '@expo/ui/swift-ui';
import * as Haptics from 'expo-haptics';
import { type ReactNode, useEffect, useState } from 'react';

import { track } from '@/data/analytics';
import { applyChanges } from '@/data/changes';
import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { LoadingView } from '@/design/components';
import { Switch } from '@/design/rows';
import { Choices, QuestionIntro, QuestionScreen, QuestionsBefore } from '@/design/question';
import { GoalQuestions } from '@/features/goal/WeightGoalSheet';
import { GymScreen } from '@/features/gyms/GymScreen';
import { useGymActions } from '@/features/gyms/useGyms';
import { DietQuestions } from '@/features/nutrition/DietPlanSheet';
import { workoutsIn } from '@/features/nutrition/dietPlan';
import { MesocycleEditorSheet, type OpenedMesocycle } from '@/features/programs/MesocycleEditorSheet';
import { useProgramActions } from '@/features/programs/useProgramActions';
import { t } from '@/l10n';
import type { Mesocycle } from '@/models/training';
import { launchScenario, scenarioQuestion } from '@/sample/scenario';
import { Tab } from '@/screens';
import { tellFailure } from '@/tellFailure';

import { AccountQuestions } from './AccountStep';
import { type OnboardingStep, noticesAccepted, onboardingDone, programsFor, questionsBefore } from './onboarding';

/**
 * Onboarding's steps, a screen each. Saving a step's answers changes the profile, and the app then
 * shows the next (`app/_layout.tsx`), so whoever leaves half way comes back to where they were.
 */
const Step = ({ step, children }: { step: OnboardingStep; children: ReactNode }) => <QuestionsBefore value={questionsBefore(step)}>{children}</QuestionsBefore>;

export const AccountStep = () => (
  <Step step="account">
    <Host style={{ flex: 1 }}>
      <AccountQuestions opensOn={scenarioQuestion(launchScenario())} />
    </Host>
  </Step>
);

export const DisclaimerStep = () => (
  <Step step="disclaimer">
    <Tab>
      <Disclaimer />
    </Tab>
  </Step>
);

export const GoalStep = () => (
  <Step step="goal">
    <Host style={{ flex: 1 }}>
      <GoalQuestions />
    </Host>
  </Step>
);

export const GymStep = () => (
  <Step step="gym">
    <Tab>
      <Gym />
    </Tab>
  </Step>
);

export const ProgramStep = () => (
  <Step step="program">
    <Tab>
      <Program />
    </Tab>
  </Step>
);

export function DietStep() {
  const { uid } = useUserData();
  return (
    <Step step="diet">
      <Host style={{ flex: 1 }}>
        <DietQuestions also={[onboardingDone(uid)]} />
      </Host>
    </Step>
  );
}

function Disclaimer() {
  const { uid, store } = useUserData();
  const [accepted, setAccepted] = useState({ disclaimer: false, privacy: false });
  const accept = async () => {
    try {
      await applyChanges(store, [noticesAccepted(uid, new Date())]);
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      track('HealthDisclaimerView_Accept_Success');
    } catch (error) {
      reportError('Could not save the consent', error);
      tellFailure(t('onboardingUnableToSaveConsent'), t('editorTryAgain'));
    }
  };
  return (
    <QuestionScreen index={0} title={t('onboardingDisclaimerTitle')} action={{ onPress: () => void accept(), isDisabled: !accepted.disclaimer || !accepted.privacy }}>
      <Section title={t('onboardingDisclaimerHeader')}>
        <Text>{t('onboardingDisclaimerText')}</Text>
      </Section>
      <Section>
        <Switch label={t('onboardingAcceptDisclaimer')} isOn={accepted.disclaimer} onChange={(disclaimer) => setAccepted((current) => ({ ...current, disclaimer }))} />
        <Switch label={t('onboardingAcceptPrivacy')} isOn={accepted.privacy} onChange={(privacy) => setAccepted((current) => ({ ...current, privacy }))} />
      </Section>
    </QuestionScreen>
  );
}

/** Goes on with a gym begun earlier, so leaving half way doesn't make a second. */
function Gym() {
  const { uid } = useUserData();
  const { begin, keepAsUsual } = useGymActions();
  const gyms = useLive(sources.gyms(uid));
  const [gymId, setGymId] = useState<string>();
  const isRead = gyms.status !== 'loading';
  const [existing] = valueOf(gyms) ?? [];
  useEffect(() => {
    if (isRead && !gymId) setGymId(existing?.id ?? begin());
  }, [isRead, gymId, existing, begin]);
  if (!gymId) return <LoadingView />;
  return <GymScreen gymId={gymId} step={{ title: t('onboardingGymTitle'), intro: <QuestionIntro subtitle={t('onboardingGymFooter')} />, onContinue: (gym) => void keepAsUsual(gym) }} />;
}

function Program() {
  const { profile } = useUserData();
  const { startPrebuilt } = useProgramActions();
  const [{ recommended, others }] = useState(() => programsFor(profile.submittedExerciseFrequency));
  const [selectedId, setSelectedId] = useState(recommended?.id);
  const [building, setBuilding] = useState<OpenedMesocycle>();
  const selected = [recommended, ...others].find((program) => program?.id === selectedId);
  const option = (program: Mesocycle) => ({
    value: program.id,
    label: program.name,
    about: t('onboardingProgramSummary', { workouts: workoutsIn(program), weeks: program.numMicrocycles }),
  });
  return (
    <MesocycleEditorSheet opened={building} onClose={() => setBuilding(undefined)}>
      <QuestionScreen
        index={0}
        title={t('onboardingProgramTitle')}
        subtitle={t('onboardingProgramSubtitle')}
        action={{ label: t('onboardingStartProgram'), isDisabled: !selected, onPress: () => selected && void startPrebuilt(selected) }}
        other={{
          label: t('onboardingBuildMyOwn'),
          onPress: () => {
            track('CreateProgramView_BuildOwn_Pressed');
            setBuilding({});
          },
        }}>
        {recommended ? (
          <Choices header={<Text>{t('onboardingRecommended')}</Text>} footer={t('onboardingRecommendedFooter')} options={[option(recommended)]} selected={selectedId} onSelect={setSelectedId} />
        ) : null}
        <Choices header={<Text>{t(recommended ? 'onboardingMorePrograms' : 'onboardingPrograms')}</Text>} options={others.map(option)} selected={selectedId} onSelect={setSelectedId} />
      </QuestionScreen>
    </MesocycleEditorSheet>
  );
}
