import { List, Section, Text, TextField } from '@expo/ui/swift-ui';
import { accessibilityLabel, foregroundStyle, lineLimit, scrollDismissesKeyboard } from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { useState } from 'react';
import { Alert } from 'react-native';

import { useUserData } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { CallToActionButton } from '@/design/components';
import { CheckRow } from '@/design/rows';
import { Colors } from '@/design/tokens';
import { FootButton } from '@/design/views';
import { t } from '@/l10n';
import type { Report } from '@/models/social';
import { SheetPage } from '@/navigation';

import { noteLimit, reportProblem } from './report';
import { useSocialSave } from './usePeople';
import { fileReport } from './writes';

type ReportSheetProps = { type: Report['targetType']; id: string; authorId: string; onClose: () => void };

const words = {
  comment: { title: 'reportCommentTitle', prompt: 'reportCommentPrompt', sent: 'reportSentComment' },
  session: { title: 'reportWorkoutTitle', prompt: 'reportWorkoutPrompt', sent: 'reportSentWorkout' },
  user: { title: 'reportProfileTitle', prompt: 'reportProfilePrompt', sent: 'reportSentProfile' },
} as const;

const reasons = [
  ['spam', 'reportReasonSpam'], ['harassment', 'reportReasonHarassment'], ['inappropriate', 'reportReasonInappropriate'], ['other', 'reportReasonOther'],
] as const;

/** Reports a comment, a workout or a profile to the moderators: a reason, and a note that only Other needs. */
export function ReportSheet({ type, id, authorId, onClose }: ReportSheetProps) {
  const { uid } = useUserData();
  const save = useSocialSave();
  const [reason, setReason] = useState<Report['reason']>();
  const [note, setNote] = useState('');
  const problem = reportProblem(reason, note);
  // Only what the button can't show by being off: a note that is too long.
  const warning = problem === 'noteTooLong' ? t('reportNoteTooLong', { count: noteLimit }) : undefined;

  const send = async () => {
    if (!reason || problem) return;
    const filed: Report = {
      id: newId(), reporterId: uid, targetType: type, targetId: id, targetAuthorId: authorId, reason, note: note.trim() || null, status: 'open', dateCreated: new Date(),
    };
    if (!(await save([fileReport(filed)], t('reportFailed'), 'ReportFlow_Report'))) return;
    void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
    // Over the sheet, which closes with it: an alert can't open over one on its way out.
    Alert.alert(t(words[type].sent), undefined, [{ text: t('settingsOk'), onPress: onClose }]);
  };

  return (
    <SheetPage title={t(words[type].title)} onClose={onClose}>
      <FootButton button={<CallToActionButton label={t('reportSend')} isDisabled={problem !== undefined} onPress={() => void send()} />}>
        <List modifiers={[scrollDismissesKeyboard('interactively')]}>
          <Section title={t(words[type].prompt)}>
            {reasons.map(([value, label]) => (
              <CheckRow key={value} title={t(label)} isSelected={reason === value} onPress={() => setReason(value)} />
            ))}
          </Section>
          <Section title={t('reportNote')} footer={warning ? <Text modifiers={[foregroundStyle(Colors.danger)]}>{warning}</Text> : undefined}>
            <TextField
              axis="vertical"
              placeholder={t(reason === 'other' ? 'reportNoteRequired' : 'reportNoteOptional')}
              onTextChange={setNote}
              modifiers={[lineLimit({ min: 3, max: 8 }), accessibilityLabel(t('reportNote'))]}
            />
          </Section>
        </List>
      </FootButton>
    </SheetPage>
  );
}
