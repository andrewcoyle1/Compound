import { Button, HStack, ProgressView, Section, Spacer, Text, TextField, VStack, useNativeState } from '@expo/ui/swift-ui';
import { accessibilityElement, accessibilityLabel, foregroundStyle, monospacedDigit, textContentType, textInputAutocapitalization } from '@expo/ui/swift-ui/modifiers';
import { getLocales } from 'expo-localization';
import { useEffect, useRef, useState } from 'react';

import { track } from '@/data/analytics';
import { type Change, applyChanges } from '@/data/changes';
import { useUserData } from '@/data/LiveProvider';
import { reportError } from '@/data/store';
import { ListRow, RowValue } from '@/design/components';
import { PhotoMenu } from '@/design/PhotoMenu';
import { Choices, QuestionScreen } from '@/design/question';
import { ControlSize, Ink, Spacing, Type } from '@/design/tokens';
import { useSession } from '@/features/auth/SessionProvider';
import { BirthPicker } from '@/features/account/BirthPicker';
import { HeightWheels } from '@/features/account/HeightWheels';
import { activities, frequencies, sexes } from '@/features/account/choices';
import { portraitPath } from '@/features/account/profileForm';
import { FigureWheels, weightUnits } from '@/features/body/LogBodySheet';
import type { Span } from '@/features/body/logBody';
import { HealthFill } from '@/features/health/HealthFill';
import { Avatar } from '@/features/social/Avatar';
import { profilePicture } from '@/features/social/profile';
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import type { User } from '@/models/user';
import { PathStack, usePath } from '@/navigation';
import { failureAdvice, useUpload } from '@/useUpload';
import { MethodInfoHeader } from '@/science/MethodInfoButton';
import { tellFailure } from '@/tellFailure';

import { type Answers, answersSaved, breakdown, nameSaved, openingAnswers } from './onboarding';

export type AccountQuestion = 'sex' | 'birth' | 'height' | 'weight' | 'frequency' | 'activity' | 'expenditure';
const questions: readonly AccountQuestion[] = ['sex', 'birth', 'height', 'weight', 'frequency', 'activity', 'expenditure'];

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
  const { isUploading, upload } = useUpload();
  const save = async (change: Change | (() => Promise<Change>), failure: string): Promise<boolean> => {
    if (isSaving.current) return false;
    isSaving.current = true;
    try {
      await applyChanges(store, [typeof change === 'function' ? await change() : change]);
      return true;
    } catch (error) {
      reportError('Could not save the profile', error);
      tellFailure(failure, failureAdvice(error, t('editorTryAgain')));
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
            <HealthFill question="sex" weights={weightAsked} onFill={answer} />
          </QuestionScreen>
        );
      case 'birth':
        return (
          <QuestionScreen index={index} title={t('onboardingDateOfBirthTitle')} subtitle={t('onboardingDateOfBirthSubtitle')} action={{ onPress: go }}>
            <BirthPicker date={answers.submittedDateOfBirth} onChange={(submittedDateOfBirth) => answer({ submittedDateOfBirth })} />
            <HealthFill question="birth" weights={weightAsked} onFill={answer} />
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
            <HealthFill question="height" weights={weightAsked} onFill={answer} />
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
            <HealthFill question="weight" weights={weightAsked} onFill={answer} />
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
            title={t('onboardingYourBurn')}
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
        isUploading={isUploading}
        onContinue={(first, last, picture) =>
          void save(async () => {
            const isNew = picture !== profile.submittedProfileImage;
            return nameSaved(uid, first, last, isNew ? { submittedProfileImage: await upload(picture, portraitPath(uid)) } : {});
          }, t('onboardingUnableToSave')).then((isSaved) => {
            if (!isSaved) return;
            track('NamePhoto_Save_Success', { has_photo: picture !== undefined });
            path.push('sex');
          })
        }
        onSignOut={() => void auth.signOut().catch((error: unknown) => reportError('Could not sign out', error))}
      />
    </PathStack>
  );
}

const definedIn = <T extends object>(value: T): T => Object.fromEntries(Object.entries(value).filter(([, field]) => field !== undefined)) as T;

type NameQuestionProps = { profile: User; isUploading: boolean; onContinue: (first: string, last: string, picture: string | undefined) => void; onSignOut: () => void };

function NameQuestion({ profile, isUploading, onContinue, onSignOut }: NameQuestionProps) {
  const [opened] = useState(() => openingName(profile));
  const [first, setFirst] = useState(opened.first);
  const [last, setLast] = useState(opened.last);
  const [picture, setPicture] = useState(profile.submittedProfileImage);
  const shown = profilePicture({ ...profile, submittedProfileImage: picture });
  const firstText = useNativeState(opened.first);
  const lastText = useNativeState(opened.last);
  const field = (name: string, type: 'givenName' | 'familyName') => [textInputAutocapitalization('words'), textContentType(type), accessibilityLabel(name)];
  return (
    <QuestionScreen
      index={0}
      title={t('onboardingNameTitle')}
      subtitle={t('onboardingNameSubtitle')}
      leave={<Button label={t('signOutButton')} onPress={onSignOut} />}
      action={{ label: isUploading ? t('progressPhotosUploading') : undefined, onPress: () => onContinue(first, last, picture), isDisabled: isUploading || first.trim() === '' }}>
      <Section title={t('onboardingNameHeader')}>
        <TextField text={firstText} placeholder={t('onboardingFirstName')} autoFocus={first === ''} onTextChange={setFirst} modifiers={field(t('onboardingFirstName'), 'givenName')} />
        <TextField text={lastText} placeholder={t('onboardingLastName')} onTextChange={setLast} modifiers={field(t('onboardingLastName'), 'familyName')} />
      </Section>
      <Section>
        <PhotoMenu
          label={
            <HStack spacing={Spacing.m}>
              <Avatar url={shown} size={ControlSize.thumbnail} />
              <Text>{t(shown ? 'onboardingChangePhoto' : 'onboardingAddPhoto')}</Text>
            </HStack>
          }
          use="square"
          isDisabled={isUploading}
          onPick={setPicture}
          onRemove={picture ? () => setPicture(undefined) : undefined}
        />
      </Section>
    </QuestionScreen>
  );
}

/** What they have said already, else what their sign-in said. */
const openingName = ({ submittedFirstName, submittedLastName, firstName, lastName }: User) => ({
  first: submittedFirstName ?? firstName ?? '',
  last: submittedLastName ?? lastName ?? '',
});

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
