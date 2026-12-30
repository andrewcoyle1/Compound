import { ContentUnavailableView, List, Picker, Section, Stepper, Text, TextField } from '@expo/ui/swift-ui';
import { accessibilityLabel, foregroundStyle, labelsHidden, pickerStyle, scrollDismissesKeyboard, tag, textInputAutocapitalization } from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { useState } from 'react';

import { confirmed } from '@/confirm';
import { useUserData } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { CallToActionButton } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors } from '@/design/tokens';
import { FootButton, SheetLock } from '@/design/views';
import { PersonCheckRow } from '@/features/social/People';
import { mutuals } from '@/features/social/circle';
import { useFollowing, useSocialSaveOnce } from '@/features/social/usePeople';
import { t } from '@/l10n';
import { SheetPage } from '@/navigation';

import { type ChallengeForm, canCreate, challengeDays, creating, isTitleTooLong, longestTitle, mostSessions, newChallengeForm } from './challenge';

/** Makes a challenge: its name, how many workouts, how long, and who is in it. */
export function NewChallengeSheet({ onClose }: { onClose: () => void }) {
  const { uid, profile } = useUserData();
  const save = useSocialSaveOnce();
  const candidates = mutuals(profile, useFollowing().following);
  const [opened] = useState(() => newChallengeForm(candidates));
  const [form, setForm] = useState(opened);
  const change = (changed: Partial<ChallengeForm>) => setForm((current) => ({ ...current, ...changed }));
  const press = (id: string) => change({ memberIds: form.memberIds.includes(id) ? form.memberIds.filter((member) => member !== id) : [...form.memberIds, id] });
  const isChanged = form.title.trim() !== '' || form.memberIds.some((id) => !opened.memberIds.includes(id));

  const create = async () => {
    if (!(await save([creating(form, { uid, id: newId(), now: new Date() })], t('createChallengeFailed'), 'CreateChallengeView_Create'))) return;
    void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
    onClose();
  };
  const close = async () => {
    if (!isChanged || (await confirmed(t('discardChangesTitle'), undefined, t('discardChangesButton')))) onClose();
  };
  return (
    <SheetLock isLocked={isChanged}>
      <SheetPage title={t('createChallengeTitle')} onClose={() => void close()}>
        {candidates.length === 0 ? (
          <ContentUnavailableView title={t('createChallengeNoOneTitle')} systemImage={Symbol.friends} description={t('createChallengeNoOneMessage')} />
        ) : (
          <FootButton button={<CallToActionButton label={t('createChallengeCreate')} isDisabled={!canCreate(form)} onPress={() => void create()} />}>
            <List modifiers={[scrollDismissesKeyboard('interactively')]}>
              <Section
                title={t('createChallengeSetup')}
                footer={isTitleTooLong(form) ? <Text modifiers={[foregroundStyle(Colors.danger)]}>{t('createChallengeNameTooLong', { count: longestTitle })}</Text> : undefined}>
                <TextField
                  placeholder={t('createChallengeName')}
                  autoFocus
                  onTextChange={(title) => change({ title })}
                  modifiers={[textInputAutocapitalization('words'), accessibilityLabel(t('createChallengeName'))]}
                />
                <Stepper
                  label={t('createChallengeTarget', { count: form.targetSessions })}
                  value={form.targetSessions}
                  min={1}
                  max={mostSessions}
                  onValueChange={(targetSessions) => change({ targetSessions })}
                />
                <Picker label={t('createChallengeDuration')} selection={form.days} onSelectionChange={(days: ChallengeForm['days']) => change({ days })} modifiers={[pickerStyle('segmented'), labelsHidden()]}>
                  {challengeDays.map((days) => (
                    <Text key={days} modifiers={[tag(days)]}>
                      {t('createChallengeDays', { count: days })}
                    </Text>
                  ))}
                </Picker>
              </Section>
              <Section title={t('createChallengeMembers')} footer={<Text>{t('createChallengeMembersFooter')}</Text>}>
                {candidates.map((person) => (
                  <PersonCheckRow key={person.userId} person={person} isSelected={form.memberIds.includes(person.userId)} onPress={() => press(person.userId)} />
                ))}
              </Section>
            </List>
          </FootButton>
        )}
      </SheetPage>
    </SheetLock>
  );
}
