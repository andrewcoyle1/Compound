import { BottomSheet, Button, Group, HStack, Image, List, Menu, NavigationStack, Section, Spacer, Text, TextField, Toolbar, ToolbarItem, VStack, useNativeState } from '@expo/ui/swift-ui';
import {
  accessibilityHidden, accessibilityHint, accessibilityLabel, buttonStyle, contentShape, disabled, environment, foregroundStyle, labelStyle, navigationBarTitleDisplayMode,
  navigationTitle, presentationDetents, scrollDismissesKeyboard, shapes, textInputAutocapitalization, tint,
} from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { type ReactNode, useState } from 'react';

import { confirmed } from '@/confirm';
import { newId } from '@/data/newId';
import { CallToActionButton, LoadingView } from '@/design/components';
import { PickerRow } from '@/design/rows';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Spacing, Type } from '@/design/tokens';
import { FootButton, SheetLock } from '@/design/views';
import { byName } from '@/features/library/workouts';
import { moved } from '@/features/nutrition/createRecipe';
import { t } from '@/l10n';
import type { Macrocycle, Mesocycle } from '@/models/training';

import { type MacrocycleDraft, adding, canSave, draftOf, isChanged, startOf } from './macrocycleDesign';
import { MesocycleHeader } from './MesocycleHeader';
import { useProgramActions } from './useProgramActions';
import { usePrograms } from './usePrograms';

/** The macrocycle to change, or none for a new one. */
export type OpenedMacrocycle = { macrocycle?: Macrocycle };

type SheetProps = {
  /** What is open, if anything. */
  opened: OpenedMacrocycle | undefined;
  onClose: () => void;
  children: ReactNode;
};

/** Puts the user's mesocycles in a row and starts them, over the view given as `children`. */
export function MacrocycleEditorSheet({ opened, onClose, children }: SheetProps) {
  return (
    <BottomSheet isPresented={opened !== undefined} onIsPresentedChange={(isOpen) => !isOpen && onClose()} anchor={children}>
      <Group modifiers={[presentationDetents(['large']), tint(Colors.accent)]}>
        <Editor macrocycle={opened?.macrocycle} onClose={onClose} />
      </Group>
    </BottomSheet>
  );
}

type EditorProps = OpenedMacrocycle & { onClose: () => void };

function Editor(props: EditorProps) {
  const { status, mesocycles } = usePrograms();
  // Which mesocycles are still there is part of what is opened.
  return status === 'loading' ? <LoadingView /> : <MacrocycleEditor {...props} mesocycles={mesocycles} />;
}

function MacrocycleEditor({ macrocycle, mesocycles, onClose }: EditorProps & { mesocycles: readonly Mesocycle[] }) {
  const { current } = usePrograms();
  const { saveMacrocycle, startMacrocycle, deleteMacrocycle } = useProgramActions();
  // As it was on opening, which is what closing would go back to.
  const [saved] = useState(macrocycle);
  const [opened] = useState(() => draftOf(saved, mesocycles));
  const [draft, setDraft] = useState(opened);
  const name = useNativeState(opened.name);
  const { entries } = draft;
  const start = startOf(draft, mesocycles);
  const isFollowed = saved !== undefined && current?.id === saved.id && current.status === 'active';
  const change = (fields: Partial<MacrocycleDraft>) => setDraft((now) => ({ ...now, ...fields }));
  const mesocycleOf = (id: string) => mesocycles.find((mesocycle) => mesocycle.id === id);

  const close = async () => {
    if (!isChanged(draft, opened) || (await confirmed(t('discardChangesTitle'), undefined, t('discardChangesButton')))) onClose();
  };
  const closeAfter = (done: Promise<boolean>) => void done.then((isDone) => isDone && onClose());
  const add = (mesocycle: Mesocycle) => {
    void Haptics.selectionAsync();
    const next = adding(draft, mesocycle, newId());
    if (next.name !== draft.name) name.value = next.name;
    setDraft(next);
  };

  return (
    <SheetLock isLocked={isChanged(draft, opened)}>
      <NavigationStack modifiers={[tint(Colors.accent)]}>
        <Toolbar modifiers={[navigationTitle(saved ? draft.name.trim() || saved.name : t('programNewMacrocycle')), navigationBarTitleDisplayMode('inline')]}>
          <FootButton
            button={
              <CallToActionButton
                label={t(isFollowed ? 'programRestartMacrocycle' : 'programStartMacrocycle')}
                isDisabled={!canSave(draft)}
                onPress={() => closeAfter(startMacrocycle(draft, saved))}
              />
            }>
            <List modifiers={[environment('editMode', 'active'), scrollDismissesKeyboard('interactively')]}>
              <Section title={t('programName')}>
                <TextField
                  text={name}
                  placeholder={t('programMacrocycleNameHint')}
                  onTextChange={(typed) => change({ name: typed })}
                  modifiers={[textInputAutocapitalization('words'), accessibilityLabel(t('programMacrocycleNameHint'))]}
                />
              </Section>
              <Section title={t('programMesocyclesTitle')} footer={<Text>{t('programMesocyclesFooter')}</Text>}>
                {entries.length === 0 ? <Hint text={t('programAddMesocyclesHint')} /> : null}
                <List.ForEach
                  data={entries}
                  keyExtractor={({ key }) => key}
                  recycling={false}
                  onMove={(from, to) => setDraft((now) => ({ ...now, entries: moved(now.entries, from, to) }))}
                  onDelete={(indices) => setDraft((now) => ({ ...now, entries: now.entries.filter((_, index) => !indices.includes(index)) }))}>
                  {({ item, index }) => {
                    const mesocycle = mesocycleOf(item.mesocycleId);
                    return (
                      <VStack alignment="leading" spacing={Spacing.xxs}>
                        <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t('programMesocycleNumber', { number: index + 1 })}</Text>
                        {mesocycle ? <MesocycleHeader mesocycle={mesocycle} /> : null}
                      </VStack>
                    );
                  }}
                </List.ForEach>
              </Section>
              {entries.length > 0 ? (
                <Section title={t('programStartAt')} footer={<Text>{t('programStartAtFooter')}</Text>}>
                  <PickerRow
                    title={t('programMesocycle')}
                    selected={start.index}
                    options={entries.map(({ mesocycleId }, index) => ({ value: index, label: t('programNumberedName', { number: index + 1, name: mesocycleOf(mesocycleId)?.name ?? '' }) }))}
                    onChange={(index) => change({ startKey: entries[index]?.key, startMicrocycle: 0 })}
                  />
                  <PickerRow
                    title={t('programMicrocycle')}
                    selected={start.microcycle}
                    options={Array.from({ length: start.microcycles }, (_, index) => ({ value: index, label: t('programMicrocycleNumber', { number: index + 1 }) }))}
                    onChange={(startMicrocycle) => change({ startMicrocycle })}
                  />
                </Section>
              ) : null}
              <Section title={t('programYourMesocycles')}>
                {mesocycles.length === 0 ? <Hint text={t('programLibraryEmptyHint')} /> : null}
                {byName([...mesocycles]).map((mesocycle) => (
                  <Button key={mesocycle.id} onPress={() => add(mesocycle)} modifiers={[buttonStyle('plain'), accessibilityHint(t('programAddMesocycleHint'))]}>
                    <HStack modifiers={[contentShape(shapes.rectangle())]}>
                      <MesocycleHeader mesocycle={mesocycle} />
                      <Spacer />
                      <Image systemName={Symbol.add} modifiers={[Type.rowTitle, foregroundStyle(Colors.accent), accessibilityHidden(true)]} />
                    </HStack>
                  </Button>
                ))}
              </Section>
            </List>
          </FootButton>
          <Toolbar.Content>
            <ToolbarItem placement="cancellationAction">
              <Button role="close" onPress={() => void close()} />
            </ToolbarItem>
            <ToolbarItem placement="confirmationAction">
              <Button
                label={t('trackerSave')}
                systemImage={Symbol.selected}
                onPress={() => closeAfter(saveMacrocycle(draft, saved))}
                modifiers={[disabled(!canSave(draft) || !isChanged(draft, opened))]}
              />
            </ToolbarItem>
            {saved ? (
              <ToolbarItem placement="topBarTrailing">
                <Menu label={t('programMore')} systemImage={Symbol.more} modifiers={[labelStyle('iconOnly')]}>
                  <Button label={t('programDeleteMacrocycle')} systemImage={Symbol.delete} role="destructive" onPress={() => closeAfter(deleteMacrocycle(saved))} />
                </Menu>
              </ToolbarItem>
            ) : null}
          </Toolbar.Content>
        </Toolbar>
      </NavigationStack>
    </SheetLock>
  );
}

const Hint = ({ text }: { text: string }) => <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{text}</Text>;
