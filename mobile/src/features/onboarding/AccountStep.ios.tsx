import { Button, DatePicker, HStack, Picker, ProgressView, Section, Spacer, Text, TextField, VStack, useNativeState } from '@expo/ui/swift-ui';
import { accessibilityElement, accessibilityLabel, datePickerStyle, foregroundStyle, frame, monospacedDigit, pickerStyle, tag, textContentType, textInputAutocapitalization } from '@expo/ui/swift-ui/modifiers';
import { getLocales } from 'expo-localization';
import * as Haptics from 'expo-haptics';
import { useEffect, useRef, useState } from 'react';
import { Alert } from 'react-native';

import { type Change, applyChanges } from '@/data/changes';
import { useUserData } from '@/data/LiveProvider';
import { reportError } from '@/data/store';
import { ListRow, RowValue, bareRow } from '@/design/components';
import { Choices, QuestionScreen } from '@/design/question';
import { ControlSize, Ink, Spacing, Type } from '@/design/tokens';
import { useSession } from '@/features/auth/SessionProvider';
import { FigureWheels, weightUnits } from '@/features/body/LogBodySheet';
import type { Span } from '@/features/body/logBody';
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import type { User } from '@/models/user';
import { PathStack, usePath } from '@/navigation';
import { MethodInfoHeader } from '@/science/MethodInfoButton';

import { type Answers, answersSaved, birthday, breakdown, centimetersIn, feetAndInches, nameSaved, openingAnswers } from './onboarding';

export type AccountQuestion = 'sex' | 'birth' | 'height' | 'weight' | 'frequency' | 'activity' | 'expenditure';
const questions: readonly AccountQuestion[] = ['sex', 'birth', 'height', 'weight', 'frequency', 'activity', 'expenditure'];

type Choice<K extends keyof User> = { value: NonNullable<User[K]>; label: string; about?: string };

const sexes: readonly Choice<'submittedGender'>[] = [
  { value: 'male', label: t('genderMale') },
  { value: 'female', label: t('genderFemale') },
  { value: 'prefer_not_to_say', label: t('genderPreferNotToSay'), about: t('genderPreferNotToSayDetail') },
];
const frequencies: readonly Choice<'submittedExerciseFrequency'>[] = [
  { value: 'never', label: t('frequencyNever') },
  { value: '1-2', label: t('frequencyOneToTwo') },
  { value: '3-4', label: t('frequencyThreeToFour') },
  { value: '5-6', label: t('frequencyFiveToSix') },
  { value: 'daily', label: t('frequencyDaily') },
];
const activities: readonly Choice<'submittedDailyActivityLevel'>[] = [
  { value: 'sedentary', label: t('activitySedentary'), about: t('activitySedentaryDetail') },
  { value: 'light', label: t('activityLight'), about: t('activityLightDetail') },
  { value: 'moderate', label: t('activityModerate'), about: t('activityModerateDetail') },
  { value: 'active', label: t('activityActive'), about: t('activityActiveDetail') },
  { value: 'very_active', label: t('activityVeryActive'), about: t('activityVeryActiveDetail') },
];

const weightAsked: Span = { min: 30, max: 500, start: 70 };

/** Who the user is and what the first estimate needs. The name is saved as it is given, and the rest together at the end. */
export function AccountQuestions({ opensOn }: { opensOn?: AccountQuestion }) {
  const { uid, profile, store } = useUserData();
  const { auth } = useSession();
  const path = usePath<AccountQuestion>();
  const { push } = path;
  const [answers, setAnswers] = useState(() => openingAnswers(profile, { isMetric: getLocales()[0]?.measurementSystem !== 'us', now: new Date() }));
  const answer = (change: Partial<Answers>) => setAnswers((current) => ({ ...current, ...change }));
  useEffect(() => {
    if (!opensOn) return;
    setAnswers((current) => ({ submittedGender: 'female', submittedExerciseFrequency: '3-4', submittedDailyActivityLevel: 'moderate', ...definedIn(current) }));
    push(...questions.slice(0, questions.indexOf(opensOn) + 1));
  }, [opensOn, push]);

  const isSaving = useRef(false);
  const save = async (change: Change, failure: string): Promise<boolean> => {
    if (isSaving.current) return false;
    isSaving.current = true;
    try {
      await applyChanges(store, [change]);
      return true;
    } catch (error) {
      reportError('Could not save the profile', error);
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Error);
      Alert.alert(failure, t('editorTryAgain'));
      return false;
    } finally {
      isSaving.current = false;
    }
  };

  const render = (question: AccountQuestion) => {
    const index = questions.indexOf(question) + 1;
    const next = questions[index];
    const go = () => next && path.push(next);
    switch (question) {
      case 'sex':
        return (
          <QuestionScreen index={index} title={t('onboardingGenderTitle')} subtitle={t('onboardingGenderSubtitle')} action={{ onPress: go, isDisabled: !answers.submittedGender }}>
            <Choices options={sexes} selected={answers.submittedGender} onSelect={(submittedGender) => answer({ submittedGender })} />
          </QuestionScreen>
        );
      case 'birth':
        return (
          <QuestionScreen index={index} title={t('onboardingDateOfBirthTitle')} subtitle={t('onboardingDateOfBirthSubtitle')} action={{ onPress: go }}>
            <BirthPicker date={answers.submittedDateOfBirth} onChange={(submittedDateOfBirth) => answer({ submittedDateOfBirth })} />
          </QuestionScreen>
        );
      case 'height':
        return (
          <QuestionScreen
            index={index}
            title={t('onboardingHeightTitle')}
            subtitle={t('onboardingHeightSubtitle')}
            action={{
              onPress() {
                // Whoever counts in feet weighs in pounds, until they say otherwise.
                if (!profile.submittedWeightUnitPreference) answer({ submittedWeightUnitPreference: answers.submittedLengthUnitPreference === 'inches' ? 'pounds' : 'kilograms' });
                go();
              },
            }}>
            <HeightWheels
              centimeters={answers.submittedHeightCentimeters}
              unit={answers.submittedLengthUnitPreference}
              onChange={(submittedHeightCentimeters) => answer({ submittedHeightCentimeters })}
              onUnitChange={(submittedLengthUnitPreference) => answer({ submittedLengthUnitPreference })}
            />
          </QuestionScreen>
        );
      case 'weight':
        return (
          <QuestionScreen index={index} title={t('onboardingWeightTitle')} subtitle={t('onboardingWeightSubtitle')} action={{ onPress: go }}>
            <FigureWheels
              label={t('logWeightWeight')}
              span={weightAsked}
              options={weightUnits}
              unitName={answers.submittedWeightUnitPreference}
              metric={answers.submittedWeightKilograms}
              onUnitChange={(submittedWeightUnitPreference) => answer({ submittedWeightUnitPreference })}
              onMetricChange={(submittedWeightKilograms) => answer({ submittedWeightKilograms })}
            />
          </QuestionScreen>
        );
      case 'frequency':
        return (
          <QuestionScreen index={index} title={t('onboardingFrequencyTitle')} subtitle={t('onboardingFrequencySubtitle')} action={{ onPress: go, isDisabled: !answers.submittedExerciseFrequency }}>
            <Choices options={frequencies} selected={answers.submittedExerciseFrequency} onSelect={(submittedExerciseFrequency) => answer({ submittedExerciseFrequency })} />
          </QuestionScreen>
        );
      case 'activity':
        return (
          <QuestionScreen index={index} title={t('onboardingActivityTitle')} subtitle={t('onboardingActivitySubtitle')} action={{ onPress: go, isDisabled: !answers.submittedDailyActivityLevel }}>
            <Choices options={activities} selected={answers.submittedDailyActivityLevel} onSelect={(submittedDailyActivityLevel) => answer({ submittedDailyActivityLevel })} />
          </QuestionScreen>
        );
      case 'expenditure':
        return (
          <QuestionScreen
            index={index}
            title={t('onboardingExpenditureTitle')}
            action={{
              onPress() {
                const change = answersSaved(uid, answers);
                if (change) void save(change, t('onboardingUnableToSaveProfile'));
              },
            }}>
            <Expenditure answers={answers} />
          </QuestionScreen>
        );
    }
  };

  return (
    <PathStack path={path} render={render}>
      <NameQuestion
        profile={profile}
        onContinue={(first, last) => void save(nameSaved(uid, first, last), t('onboardingUnableToSave')).then((isSaved) => isSaved && path.push('sex'))}
        onSignOut={() => void auth.signOut().catch((error: unknown) => reportError('Could not sign out', error))}
      />
    </PathStack>
  );
}

const definedIn = <T extends object>(value: T): T => Object.fromEntries(Object.entries(value).filter(([, field]) => field !== undefined)) as T;

type NameQuestionProps = { profile: User; onContinue: (first: string, last: string) => void; onSignOut: () => void };

function NameQuestion({ profile, onContinue, onSignOut }: NameQuestionProps) {
  const [opened] = useState(() => openingName(profile));
  const [first, setFirst] = useState(opened.first);
  const [last, setLast] = useState(opened.last);
  const firstText = useNativeState(opened.first);
  const lastText = useNativeState(opened.last);
  const field = (name: string, type: 'givenName' | 'familyName') => [textInputAutocapitalization('words'), textContentType(type), accessibilityLabel(name)];
  return (
    <QuestionScreen
      index={0}
      title={t('onboardingNameTitle')}
      subtitle={t('onboardingNameSubtitle')}
      leave={<Button label={t('signOutButton')} onPress={onSignOut} />}
      action={{ onPress: () => onContinue(first, last), isDisabled: first.trim() === '' }}>
      <Section title={t('onboardingNameHeader')}>
        <TextField text={firstText} placeholder={t('onboardingFirstName')} autoFocus={first === ''} onTextChange={setFirst} modifiers={field(t('onboardingFirstName'), 'givenName')} />
        <TextField text={lastText} placeholder={t('onboardingLastName')} onTextChange={setLast} modifiers={field(t('onboardingLastName'), 'familyName')} />
      </Section>
    </QuestionScreen>
  );
}

/** What they have said already, else what their sign-in said. */
const openingName = ({ submittedFirstName, submittedLastName, firstName, lastName }: User) => ({
  first: submittedFirstName ?? firstName ?? '',
  last: submittedLastName ?? lastName ?? '',
});

function BirthPicker({ date, onChange }: { date: Date; onChange: (date: Date) => void }) {
  const [range] = useState(() => {
    const now = new Date();
    return { start: new Date(now.getFullYear() - 120, now.getMonth(), now.getDate()), end: now };
  });
  return (
    <Section>
      <DatePicker
        title={t('onboardingDateOfBirth')}
        selection={date}
        range={range}
        displayedComponents={['date']}
        onDateChange={(picked) => onChange(birthday(picked))}
        modifiers={[datePickerStyle('wheel'), ...bareRow]}
      />
    </Section>
  );
}

const span = (from: number, to: number) => Array.from({ length: to - from + 1 }, (_, index) => from + index);
const heights = { centimeters: span(100, 250), feet: span(3, 8), inches: span(0, 11) };

type HeightWheelsProps = {
  centimeters: number;
  unit: 'centimeters' | 'inches';
  onChange: (centimeters: number) => void;
  onUnitChange: (unit: 'centimeters' | 'inches') => void;
};

function HeightWheels({ centimeters, unit, onChange, onUnitChange }: HeightWheelsProps) {
  const { feet, inches } = feetAndInches(centimeters);
  const wheel = (label: string, values: number[], selected: number, text: (value: number) => string, onSelect: (value: number) => void) => (
    <Picker label={label} selection={selected} onSelectionChange={onSelect} modifiers={[pickerStyle('wheel')]}>
      {values.map((value) => (
        <Text key={value} modifiers={[tag(value)]}>
          {text(value)}
        </Text>
      ))}
    </Picker>
  );
  return (
    <>
      <Section>
        <Picker label={t('onboardingUnits')} selection={unit} onSelectionChange={onUnitChange} modifiers={[pickerStyle('segmented'), ...bareRow]}>
          <Text modifiers={[tag('centimeters')]}>{t('logMeasurementMetric')}</Text>
          <Text modifiers={[tag('inches')]}>{t('onboardingImperial')}</Text>
        </Picker>
      </Section>
      <Section>
        <HStack key={unit} spacing={0} modifiers={[frame({ height: ControlSize.wheel }), ...bareRow]}>
          {unit === 'centimeters' ? (
            wheel(t('unitCentimeters'), heights.centimeters, Math.round(centimeters), (value) => t('onboardingCentimetres', { value }), onChange)
          ) : (
            <>
              {wheel(t('onboardingFeetLabel'), heights.feet, feet, (value) => t('onboardingFeet', { value }), (value) => onChange(centimetersIn({ feet: value, inches })))}
              {wheel(t('unitInches'), heights.inches, inches, (value) => t('onboardingInches', { value }), (value) => onChange(centimetersIn({ feet, inches: value })))}
            </>
          )}
        </HStack>
      </Section>
    </>
  );
}

function Expenditure({ answers }: { answers: Answers }) {
  const { total, resting, activity, digestion, multiplier } = breakdown(answers, new Date());
  const part = (name: string, kcal: number) => (
    <VStack spacing={Spacing.s} modifiers={[accessibilityElement('combine')]}>
      <HStack>
        <Text>{name}</Text>
        <Spacer />
        <RowValue>{format.kcal(kcal)}</RowValue>
      </HStack>
      <ProgressView value={kcal / total} />
    </VStack>
  );
  const row = (title: string, value: string) => <ListRow title={title} accessory={<RowValue>{value}</RowValue>} />;
  return (
    <>
      <Section header={<MethodInfoHeader title={t('onboardingExpenditureHeader')} method="formula-expenditure" />} footer={<Text>{t('onboardingExpenditureFooter')}</Text>}>
        <HStack alignment="firstTextBaseline" spacing={Spacing.s} modifiers={[accessibilityElement('combine')]}>
          <Text modifiers={[Type.display, monospacedDigit()]}>{formatNumber(total)}</Text>
          <Text modifiers={[Type.sectionTitle, foregroundStyle(Ink.secondary)]}>{t('onboardingKcalPerDay')}</Text>
        </HStack>
      </Section>
      <Section header={<MethodInfoHeader title={t('onboardingBreakdown')} method="thermic-effect-of-food" />}>
        {part(t('onboardingRestingCalories'), resting)}
        {part(t('onboardingActivityCalories'), activity)}
        {part(t('onboardingDigestionCalories'), digestion)}
      </Section>
      <Section header={<MethodInfoHeader title={t('onboardingHowCalculated')} method="resting-metabolic-rate" />} footer={<Text>{t('onboardingHowCalculatedFooter')}</Text>}>
        {row(t('onboardingRestingCalories'), format.kcal(resting))}
        {row(t('onboardingPhysicalActivityLevel'), `× ${formatNumber(multiplier, 2)}`)}
        {row(t('onboardingTotal'), format.kcal(total))}
      </Section>
    </>
  );
}
