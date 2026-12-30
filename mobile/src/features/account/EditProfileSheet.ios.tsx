import { Button, HStack, List, Section, Text, TextField, Toolbar, ToolbarItem, VStack, useNativeState } from '@expo/ui/swift-ui';
import {
  accessibilityLabel, disabled, frame, navigationBarTitleDisplayMode, navigationTitle, scrollDismissesKeyboard, textContentType, textInputAutocapitalization,
} from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { type ReactNode, useEffect, useState } from 'react';

import { confirmed } from '@/confirm';
import { track } from '@/data/analytics';
import { applyChanges } from '@/data/changes';
import { useUserData } from '@/data/LiveProvider';
import { reportError } from '@/data/store';
import { ListRowButton, bareRow } from '@/design/components';
import { PhotoMenu } from '@/design/PhotoMenu';
import { PickerRow, ToggleRow } from '@/design/rows';
import { Symbol } from '@/design/symbols';
import { ControlSize, Spacing, Type } from '@/design/tokens';
import { SheetLock } from '@/design/views';
import { useSession } from '@/features/auth/SessionProvider';
import { Avatar } from '@/features/social/Avatar';
import { profilePicture } from '@/features/social/profile';
import * as format from '@/format';
import { t } from '@/l10n';
import { PathStack, usePath } from '@/navigation';
import { tellFailure } from '@/tellFailure';
import { failureAdvice, useUpload } from '@/useUpload';

import { BirthPicker } from './BirthPicker';
import { HeightWheels } from './HeightWheels';
import { UsernameScreen } from './UsernameScreen';
import { birthday } from './birthday';
import { activities, cardioLevels, frequencies, sexes } from './choices';
import { heightText } from './height';
import { profileChange } from './profileChange';
import { type ProfileForm, hasName, openingForm, portraitPath, profileSaved } from './profileForm';

type Step = 'username' | 'birth' | 'height';

/** Who the user is, and what the calorie estimate knows of them. The username and privacy are saved as they are changed, and the rest by Save. */
export function EditProfileSheet({ opensOn, onClose }: { opensOn?: 'username'; onClose: () => void }) {
  const { uid, profile, store } = useUserData();
  const { images } = useSession();
  const { isUploading, upload } = useUpload();
  const path = usePath<Step>();
  const { push } = path;
  const [opened] = useState(() => openingForm(profile));
  const [form, setForm] = useState(opened);
  const change = (changed: Partial<ProfileForm>) => setForm((current) => ({ ...current, ...changed }));
  const saved = profileSaved(uid, opened, form);
  const picture = profilePicture({ ...profile, submittedProfileImage: form.submittedProfileImage });
  const unit = profile.submittedLengthUnitPreference ?? 'centimeters';
  useEffect(() => {
    if (opensOn) push(opensOn);
  }, [opensOn, push]);

  const save = async () => {
    if (!saved || isUploading) return;
    try {
      const { submittedProfileImage: picture } = form;
      const isNew = picture !== opened.submittedProfileImage;
      const address = isNew ? await upload(picture, portraitPath(uid)) : picture;
      const change = profileSaved(uid, opened, { ...form, submittedProfileImage: address });
      if (change) await applyChanges(store, [change]);
      if (isNew && !picture) void images.remove(portraitPath(uid)).catch((error: unknown) => reportError('Could not remove the old profile picture', error));
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      track('AccountView_SaveProfile_Success');
      onClose();
    } catch (error) {
      reportError('Could not save the profile', error);
      tellFailure(t('editProfileSaveFailedTitle'), failureAdvice(error, t('editorTryAgain')));
    }
  };
  const close = async () => {
    if (!saved || (await confirmed(t('discardChangesTitle'), undefined, t('discardChangesButton')))) onClose();
  };
  const setPrivate = (isPrivate: boolean) => {
    track('AccountView_Privacy_Toggle', { is_private: isPrivate });
    void applyChanges(store, [profileChange(uid, { isPrivate })]).catch((error: unknown) => {
      reportError('Could not change the privacy', error);
      tellFailure(t('editProfilePrivacyFailed'));
    });
  };

  const render = (step: Step) => {
    switch (step) {
      case 'username':
        return <UsernameScreen onSaved={path.pop} />;
      case 'birth':
        return (
          <Page title={t('onboardingDateOfBirth')}>
            <BirthPicker date={form.submittedDateOfBirth ?? adult()} onChange={(submittedDateOfBirth) => change({ submittedDateOfBirth })} />
          </Page>
        );
      case 'height':
        return (
          <Page title={t('editProfileHeight')}>
            <HeightWheels
              centimeters={form.submittedHeightCentimeters ?? 175}
              unit={unit}
              onChange={(submittedHeightCentimeters) => change({ submittedHeightCentimeters })}
            />
          </Page>
        );
    }
  };
  /** Opening the wheels with nothing set takes what they show, as nothing else would save it. */
  const openHeight = () => {
    if (form.submittedHeightCentimeters === undefined) change({ submittedHeightCentimeters: 175 });
    path.push('height');
  };
  const openBirth = () => {
    if (!form.submittedDateOfBirth) change({ submittedDateOfBirth: adult() });
    path.push('birth');
  };

  return (
    <SheetLock isLocked={saved !== undefined}>
      <PathStack path={path} render={render}>
        <Toolbar modifiers={[navigationTitle(t('editProfileTitle')), navigationBarTitleDisplayMode('inline')]}>
          <List modifiers={[scrollDismissesKeyboard('interactively')]}>
            <Section>
              <HStack modifiers={[frame({ maxWidth: Infinity }), ...bareRow]}>
                <PhotoMenu
                  label={
                    <VStack spacing={Spacing.s}>
                      <Avatar url={picture} size={ControlSize.portrait} />
                      <Text modifiers={[Type.rowDetail]}>{isUploading ? t('progressPhotosUploading') : t(picture ? 'editProfileChangePhoto' : 'editProfileAddPhoto')}</Text>
                    </VStack>
                  }
                  use="square"
                  isDisabled={isUploading}
                  onPick={(submittedProfileImage) => change({ submittedProfileImage })}
                  onRemove={form.submittedProfileImage ? () => change({ submittedProfileImage: undefined }) : undefined}
                />
              </HStack>
            </Section>
            <Section title={t('editProfileProfileHeader')}>
              <ListRowButton
                title={t('profileUsername')}
                detail={profile.username ? t('profileUsernameHandle', { username: profile.username }) : t('profileNotSet')}
                onPress={() => path.push('username')}
              />
              <NameField label={t('onboardingFirstName')} content="givenName" opened={opened.submittedFirstName} onChange={(submittedFirstName) => change({ submittedFirstName })} />
              <NameField label={t('editProfileLastName')} content="familyName" opened={opened.submittedLastName} onChange={(submittedLastName) => change({ submittedLastName })} />
              <ListRowButton title={t('onboardingDateOfBirth')} detail={form.submittedDateOfBirth ? format.date(form.submittedDateOfBirth) : t('profileNotSet')} onPress={openBirth} />
              <OptionalPicker title={t('editProfileSex')} options={sexes} selected={form.submittedGender} onChange={(submittedGender) => change({ submittedGender })} />
              <ListRowButton
                title={t('editProfileHeight')}
                detail={form.submittedHeightCentimeters === undefined ? t('profileNotSet') : heightText(form.submittedHeightCentimeters, unit)}
                onPress={openHeight}
              />
              <OptionalPicker
                title={t('editProfileCardioExperience')}
                options={cardioLevels}
                selected={form.submittedCardioFitnessLevel}
                onChange={(submittedCardioFitnessLevel) => change({ submittedCardioFitnessLevel })}
              />
              <OptionalPicker
                title={t('editProfileExerciseFrequency')}
                options={frequencies}
                selected={form.submittedExerciseFrequency}
                onChange={(submittedExerciseFrequency) => change({ submittedExerciseFrequency })}
              />
              <OptionalPicker
                title={t('editProfileDailyActivity')}
                options={activities}
                selected={form.submittedDailyActivityLevel}
                onChange={(submittedDailyActivityLevel) => change({ submittedDailyActivityLevel })}
              />
            </Section>
            <Section title={t('editProfilePrivacyHeader')} footer={<Text>{t('editProfilePrivacyFooter')}</Text>}>
              <ToggleRow title={t('editProfilePrivateProfile')} isOn={profile.isPrivate ?? false} onChange={setPrivate} />
            </Section>
          </List>
          <Toolbar.Content>
            <ToolbarItem placement="cancellationAction">
              <Button role="close" onPress={() => void close()} />
            </ToolbarItem>
            <ToolbarItem placement="confirmationAction">
              <Button label={t('logWeightSave')} systemImage={Symbol.selected} onPress={() => void save()} modifiers={[disabled(!saved || !hasName(form) || isUploading)]} />
            </ToolbarItem>
          </Toolbar.Content>
        </Toolbar>
      </PathStack>
    </SheetLock>
  );
}

/** Where the wheels open with no date of birth. */
const adult = () => birthday(new Date(new Date().getFullYear() - 18, 0, 1));

const Page = ({ title, children }: { title: string; children: ReactNode }) => (
  <List modifiers={[navigationTitle(title), navigationBarTitleDisplayMode('inline')]}>{children}</List>
);

function NameField({ label, content, opened, onChange }: { label: string; content: 'givenName' | 'familyName'; opened: string; onChange: (name: string) => void }) {
  const text = useNativeState(opened);
  return <TextField text={text} placeholder={label} onTextChange={onChange} modifiers={[textInputAutocapitalization('words'), textContentType(content), accessibilityLabel(label)]} />;
}

type OptionalPickerProps<T extends string> = { title: string; options: readonly { value: T; label: string }[]; selected?: T; onChange: (value: T | undefined) => void };

/** A row that picks one of a few answers, or none. */
function OptionalPicker<T extends string>({ title, options, selected, onChange }: OptionalPickerProps<T>) {
  const all: { value: T | ''; label: string }[] = [{ value: '', label: t('editProfileNotSpecified') }, ...options.map(({ value, label }) => ({ value, label }))];
  return <PickerRow title={title} options={all} selected={selected ?? ''} onChange={(value) => onChange(value === '' ? undefined : value)} />;
}
