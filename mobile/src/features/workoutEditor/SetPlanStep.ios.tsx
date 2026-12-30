import { Button, HStack, List, Section, Stepper, Text, Toolbar } from '@expo/ui/swift-ui';
import {
  accessibilityAddTraits, buttonStyle, contentShape, frame, navigationBarTitleDisplayMode, navigationTitle, scrollDismissesKeyboard, shapes,
} from '@expo/ui/swift-ui/modifiers';

import { Chip, Spacer } from '@/design/components';
import { NumberField } from '@/design/fields';
import { picked } from '@/design/picked';
import { PickerRow } from '@/design/rows';
import { ControlSize, Ink, Spacing, Tinted } from '@/design/tokens';
import { t } from '@/l10n';
import type { SetTarget } from '@/models/training';

import {
  dropStep, dropSteps, holdChoices, holdSeconds, kindOf, mostDrops, mostMiniSets, partialChoices, plansMiniSets, setKinds, typedReps, withKind,
} from './editor';
import { dropStepText, kindName } from './text';

/** A menu's tag for partials that go on to failure. */
const toFailure = 0;

/** What a set asks for past its reps. */
export function SetPlanStep({ target, onChange }: { target: SetTarget; onChange: (target: SetTarget) => void }) {
  const kind = kindOf(target);
  const set = (change: Partial<SetTarget>) => onChange({ ...target, ...change });
  const typed = (reps?: number) => (reps === undefined ? '' : String(reps));
  const { dropCount = 1, miniSetCount = 1 } = target;
  return (
    <Toolbar modifiers={[navigationTitle(t('editorSetNumber', { number: target.setNumber })), navigationBarTitleDisplayMode('inline')]}>
      <List modifiers={[scrollDismissesKeyboard('interactively')]}>
        <Section footer={<Text>{t('editorSetPlanFooter')}</Text>}>
          <PickerRow
            title={t('editorSetType')}
            selected={kind}
            options={setKinds.map((value) => ({ value, label: kindName(value) }))}
            onChange={(value) => onChange(withKind(target, value))}
          />
          {kind === 'drop' ? (
            <>
              <Stepper label={t('editorDrops', { count: dropCount })} value={dropCount} min={1} max={Math.max(mostDrops, dropCount)} onValueChange={(count) => set({ dropCount: count })} />
              <HStack spacing={Spacing.s}>
                <Text>{t('editorEachDrop')}</Text>
                <Spacer />
                {dropSteps.map((percent) => (
                  <DropStep key={percent} percent={percent} isSelected={dropStep(target) === percent} onPress={() => set({ dropStepPercent: percent })} />
                ))}
              </HStack>
              <NumberField
                name={t('editorRepsOnEachDrop')}
                placeholder={t('editorToFailureTitle')}
                typed={typed(target.dropReps)}
                onTextChange={(text) => set({ dropReps: typedReps(text) })}
              />
            </>
          ) : null}
          {plansMiniSets(kind) ? (
            <Stepper
              label={t('editorMiniSets', { count: miniSetCount })}
              value={miniSetCount}
              min={1}
              max={Math.max(mostMiniSets, miniSetCount)}
              onValueChange={(count) => set({ miniSetCount: count })}
            />
          ) : null}
          {kind === 'amrap' ? (
            <NumberField
              name={t('editorTargetReps')}
              placeholder={t('editorOptional')}
              typed={typed(target.amrapTargetReps)}
              onTextChange={(text) => set({ amrapTargetReps: typedReps(text) })}
            />
          ) : null}
          {kind === 'partials' ? (
            <PickerRow
              title={t('editorPartialReps')}
              selected={target.partialReps ?? toFailure}
              options={[{ value: toFailure, label: t('editorToFailureTitle') }, ...partialChoices(target).map((count) => ({ value: count, label: t('editorPartials', { count }) }))]}
              onChange={(count) => set({ partialReps: count === toFailure ? undefined : count })}
            />
          ) : null}
          {kind === 'stretch' || kind === 'hold' ? (
            <PickerRow
              title={t('editorDuration')}
              selected={holdSeconds(target)}
              options={holdChoices(target).map((seconds) => ({ value: seconds, label: t('editorSeconds', { seconds }) }))}
              onChange={(seconds) => set({ holdSeconds: seconds })}
            />
          ) : null}
        </Section>
      </List>
    </Toolbar>
  );
}

const DropStep = ({ percent, isSelected, onPress }: { percent: number; isSelected: boolean; onPress: () => void }) => (
  <Button onPress={picked(onPress)} modifiers={[buttonStyle('plain'), ...(isSelected ? [accessibilityAddTraits(['isSelected'])] : [])]}>
    <HStack modifiers={[frame({ minHeight: ControlSize.row }), contentShape(shapes.rectangle())]}>
      {isSelected ? <Chip text={dropStepText(percent)} /> : <Chip text={dropStepText(percent)} ink={Ink.secondary} fill={Tinted.secondary} />}
    </HStack>
  </Button>
);
