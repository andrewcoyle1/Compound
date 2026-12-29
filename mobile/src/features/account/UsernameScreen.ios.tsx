import { Button, HStack, List, ProgressView, Section, Text, TextField, Toolbar, ToolbarItem, useNativeState } from '@expo/ui/swift-ui';
import {
  accessibilityLabel, autocorrectionDisabled, controlSize, disabled, foregroundStyle, navigationBarTitleDisplayMode, navigationTitle, onSubmit, submitLabel, textContentType,
  textInputAutocapitalization,
} from '@expo/ui/swift-ui/modifiers';

import { IconLine } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Spacing } from '@/design/tokens';
import { t } from '@/l10n';

import { type UsernameStatus, useUsername } from './useUsername';
import { usernameLength } from './username';

/** Choosing a username, checked as it is typed. */
export function UsernameScreen({ onSaved }: { onSaved: () => void }) {
  const { opened, status, isSaving, type, save } = useUsername(onSaved);
  const text = useNativeState(opened);
  const canSave = status === 'available' && !isSaving;
  return (
    <Toolbar modifiers={[navigationTitle(t('usernameTitle')), navigationBarTitleDisplayMode('inline')]}>
      <List>
        <Section footer={<Status status={status} />}>
          <HStack spacing={Spacing.xxs}>
            <Text modifiers={[foregroundStyle(Ink.secondary)]}>@</Text>
            <TextField
              text={text}
              placeholder={t('usernamePlaceholder')}
              autoFocus
              onTextChange={type}
              modifiers={[
                textInputAutocapitalization('never'),
                autocorrectionDisabled(),
                textContentType('username'),
                accessibilityLabel(t('usernameTitle')),
                submitLabel('done'),
                onSubmit(() => canSave && void save()),
              ]}
            />
          </HStack>
        </Section>
      </List>
      <Toolbar.Content>
        <ToolbarItem placement="confirmationAction">
          {isSaving ? <ProgressView /> : <Button label={t('usernameSave')} systemImage={Symbol.selected} onPress={() => void save()} modifiers={[disabled(!canSave)]} />}
        </ToolbarItem>
      </Toolbar.Content>
    </Toolbar>
  );
}

const problems = {
  characters: () => t('usernameInvalidCharacters'),
  tooShort: () => t('usernameTooShort', { count: usernameLength.min }),
  tooLong: () => t('usernameTooLong', { count: usernameLength.max }),
  edgeDot: () => t('usernameEdgeDot'),
};

function Status({ status }: { status: UsernameStatus }) {
  switch (status) {
    case 'idle':
      return <Text>{t('usernameIdle')}</Text>;
    case 'current':
      return <Text>{t('usernameCurrent')}</Text>;
    case 'checking':
      return (
        <HStack spacing={Spacing.s}>
          <ProgressView modifiers={[controlSize('mini')]} />
          <Text>{t('usernameChecking')}</Text>
        </HStack>
      );
    case 'available':
      return <IconLine title={t('usernameAvailable')} systemImage={Symbol.success} iconInk={Colors.success} modifiers={[foregroundStyle(Ink.primary)]} />;
    case 'taken':
      return <IconLine title={t('usernameTaken')} systemImage={Symbol.error} />;
    case 'failed':
      return <Text>{t('usernameFailed')}</Text>;
    default:
      return <IconLine title={problems[status]()} systemImage={Symbol.warning} />;
  }
}
