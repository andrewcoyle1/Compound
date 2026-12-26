import { BottomSheet, Button, HStack, List, Section, Spacer, SwipeActions, Text, Toggle, Toolbar, ToolbarItem, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityLabel, buttonStyle, contentShape, disabled, foregroundStyle, frame, labelStyle, labelsHidden, navigationBarTitleDisplayMode, navigationTitle, scrollDismissesKeyboard,
  scrollIndicators, shapes,
} from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { useState } from 'react';

import { newId } from '@/data/newId';
import { ListRow } from '@/design/components';
import { NumberField } from '@/design/fields';
import { ToggleRow } from '@/design/rows';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Spacing, Type } from '@/design/tokens';
import { amountText, enteredAmount, enteredFigure } from '@/features/nutrition/logMeal';
import { type WeightUnit, weightSymbol } from '@/format';
import { t } from '@/l10n';
import type { GymProfile } from '@/models/gym';

import {
  type StackList, type StackMachine, type WeightStack, addOnProblem, addStackProblem, addingPinWeight, addingStack, deletingStack, isCustom, itemOf, newStack, openingUnit, pinWeightProblem,
  repairedStack, stacksIn, updatingItem, updatingStack,
} from './gym';
import { GymSheet, NameSection, Problem, UnitChoice } from './GymSheet';
import { addOnProblemText, addStackProblems, pinProblemText, stackText, weightText } from './gymText';
import type { ChangeGym } from './useGyms';
import { NoWeights } from './WeightsScreen';

type StacksScreenProps = { gym: GymProfile; list: StackList; id: string; change: ChangeGym };

/** A cable or pin-loaded machine's stacks, a unit at a time. */
export function StacksScreen({ gym, list, id, change }: StacksScreenProps) {
  const machine = itemOf(gym, list, id);
  const [unit, setUnit] = useState(() => openingUnit(gym, list, id));
  const [openedAs] = useState(machine?.name ?? '');
  const [isPresented, setIsPresented] = useState(false);
  // The stack being edited, or none for a new one. It outlives the sheet's closing, so that doesn't empty on its way out.
  const [editing, setEditing] = useState<WeightStack>();
  if (!machine) return null;

  const edit = (update: (machine: StackMachine) => StackMachine) => change((current) => updatingItem(current, list, id, update));
  const present = (stack?: WeightStack) => {
    setEditing(stack);
    setIsPresented(true);
  };
  const close = () => setIsPresented(false);
  const stacks = stacksIn(machine, unit);
  return (
    <BottomSheet
      isPresented={isPresented}
      onIsPresentedChange={setIsPresented}
      anchor={
        <Toolbar modifiers={[navigationTitle(machine.name), navigationBarTitleDisplayMode('inline')]}>
          <List modifiers={[scrollIndicators('hidden'), scrollDismissesKeyboard('interactively')]}>
            {/* Left blank, it keeps the name it had. */}
            {isCustom(list, id) ? <NameSection name={openedAs} onChange={(name) => edit((current) => ({ ...current, name: name.trim() || openedAs }))} /> : null}
            <Section
              header={
                <HStack>
                  <Text>{t('gymWeights')}</Text>
                  <Spacer />
                  <UnitChoice unit={unit} onChange={setUnit} />
                </HStack>
              }>
              {stacks.length === 0 ? <NoWeights unit={unit} /> : null}
              {stacks.map((stack) => (
                <SwipeActions key={stack.id}>
                  <StackRow stack={stack} onEdit={() => present(stack)} onActiveChange={(isActive) => edit((current) => updatingStack(current, stack.id, (one) => ({ ...one, isActive })))} />
                  <SwipeActions.Actions edge="trailing">
                    <Button label={t('gymDelete')} systemImage={Symbol.delete} role="destructive" onPress={() => edit((current) => deletingStack(current, stack.id))} />
                  </SwipeActions.Actions>
                </SwipeActions>
              ))}
            </Section>
          </List>
          <Toolbar.Content>
            <ToolbarItem placement="topBarTrailing">
              <Button label={t('gymAddRange')} systemImage={Symbol.add} onPress={() => present()} modifiers={[labelStyle('iconOnly')]} />
            </ToolbarItem>
          </Toolbar.Content>
        </Toolbar>
      }>
      {editing ? (
        <EditStackSheet key={editing.id} opened={editing} onChange={(stack) => edit((current) => updatingStack(current, stack.id, ({ isActive }) => ({ ...stack, isActive })))} onClose={close} />
      ) : (
        <AddStackSheet
          machine={machine}
          unit={unit}
          onClose={close}
          onAdd={(stack) => {
            edit((current) => addingStack(current, stack));
            void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
            close();
          }}
        />
      )}
    </BottomSheet>
  );
}

function StackRow({ stack, onEdit, onActiveChange }: { stack: WeightStack; onEdit: () => void; onActiveChange: (isActive: boolean) => void }) {
  return (
    <HStack spacing={Spacing.m}>
      <VStack alignment="leading" spacing={Spacing.xxs} modifiers={[frame({ maxWidth: Infinity, alignment: 'leading' })]}>
        <Text modifiers={[Type.rowTitle]}>{stack.name}</Text>
        <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{stackText(stack)}</Text>
        <Button onPress={onEdit} modifiers={[buttonStyle('borderless'), accessibilityLabel(`${t('gymEditRange')}, ${stack.name}`)]}>
          <Text modifiers={[Type.rowDetailStrong, foregroundStyle(Colors.accent), frame({ minHeight: ControlSize.row }), contentShape(shapes.rectangle())]}>{t('gymEditRange')}</Text>
        </Button>
      </VStack>
      <Toggle label={`${stack.name}, ${t('gymAvailable')}`} isOn={stack.isActive} onIsOnChange={onActiveChange} modifiers={[labelsHidden()]} />
    </HStack>
  );
}

/** An even stack's three numbers. */
function GridFields({ stack, onChange }: { stack: WeightStack; onChange: (fields: Partial<WeightStack>) => void }) {
  const field = (name: string, key: 'minWeight' | 'maxWeight' | 'increment') => (
    <NumberField name={name} typed={amountText(stack[key])} unit={weightSymbol(stack.unit)} onTextChange={(typed) => onChange({ [key]: enteredAmount(typed) })} />
  );
  return (
    <>
      {field(t('gymLightestPin'), 'minWeight')}
      {field(t('gymHeaviestPin'), 'maxWeight')}
      {field(t('gymIncrement'), 'increment')}
    </>
  );
}

function AddStackSheet({ machine, unit, onClose, onAdd }: { machine: StackMachine; unit: WeightUnit; onClose: () => void; onAdd: (stack: WeightStack) => void }) {
  const [draft, setDraft] = useState(() => newStack(newId(), unit));
  const change = (fields: Partial<WeightStack>) => setDraft((current) => ({ ...current, ...fields }));
  const isNamed = draft.name.trim() !== '';
  const problem = addStackProblem(machine.ranges, draft);
  return (
    <GymSheet title={t('gymAddRange')} onClose={onClose} add={{ isDisabled: problem !== undefined || !isNamed, onPress: () => onAdd({ ...draft, name: draft.name.trim() }) }}>
      <NameSection title={t('gymLabel')} name="" autoFocus onChange={(name) => change({ name })} />
      <Section>
        <GridFields stack={draft} onChange={change} />
        {problem ? <Problem>{t(addStackProblems[problem])}</Problem> : null}
      </Section>
    </GymSheet>
  );
}

/** A stack's pins, evenly spaced or each listed, and the weights that go on top. The machine always holds a stack that can be used, whatever is half typed here. */
function EditStackSheet({ opened, onChange, onClose }: { opened: WeightStack; onChange: (stack: WeightStack) => void; onClose: () => void }) {
  const [stack, setStack] = useState(opened);
  const set = (fields: Partial<WeightStack>) => {
    const next = { ...stack, ...fields };
    setStack(next);
    onChange(repairedStack(next, opened.increment));
  };
  const { weights, addOns, unit } = stack;
  const without = (list: readonly number[], index: number) => list.filter((_, place) => place !== index);
  return (
    <GymSheet title={t('gymEditRange')} onClose={onClose}>
      {weights ? null : (
        <Section title={stack.name}>
          <GridFields stack={stack} onChange={set} />
        </Section>
      )}
      <Section footer={<Text>{t('gymUnevenFooter')}</Text>}>
        <ToggleRow title={t('gymUnevenStack')} isOn={weights !== undefined} onChange={(isUneven) => set({ weights: isUneven ? [] : undefined })} />
        {weights?.map((weight, index) => (
          <WeightLine key={weight} title={weightText(weight, unit)} onDelete={() => set({ weights: without(weights, index) })} />
        ))}
        {weights ? (
          <AddField
            key={`pins ${weights.length}`}
            name={t('gymPinWeight')}
            unit={unit}
            problem={(value) => {
              const problem = pinWeightProblem(stack, value);
              return problem && pinProblemText(problem);
            }}
            onAdd={(value) => set({ weights: addingPinWeight(stack, value).weights })}
          />
        ) : null}
      </Section>
      <Section title={t('gymAddOnWeights')} footer={<Text>{t('gymAddOnsFooter')}</Text>}>
        {addOns.map((weight, index) => (
          <WeightLine key={`${index} ${weight}`} title={`+${weightText(weight, unit)}`} onDelete={() => set({ addOns: without(addOns, index) })} />
        ))}
        <AddField
          key={`add-ons ${addOns.length}`}
          name={t('gymAddOnWeight')}
          unit={unit}
          problem={(value) => {
            const problem = addOnProblem(stack, value);
            return problem && addOnProblemText(problem);
          }}
          onAdd={(value) => set({ addOns: [...addOns, value] })}
        />
      </Section>
    </GymSheet>
  );
}

const WeightLine = ({ title, onDelete }: { title: string; onDelete: () => void }) => (
  <SwipeActions>
    <ListRow title={title} />
    <SwipeActions.Actions edge="trailing">
      <Button label={t('gymDelete')} systemImage={Symbol.delete} role="destructive" onPress={onDelete} />
    </SwipeActions.Actions>
  </SwipeActions>
);

/** A weight to add to a list. It is made anew, and so emptied, after each. */
function AddField({ name, unit, problem: problemWith, onAdd }: { name: string; unit: WeightUnit; problem: (value: number) => string | undefined; onAdd: (value: number) => void }) {
  const [typed, setTyped] = useState('');
  const value = enteredFigure(typed);
  const problem = value === undefined ? undefined : problemWith(value);
  return (
    <>
      <HStack spacing={Spacing.m}>
        <NumberField name={name} unit={weightSymbol(unit)} onTextChange={setTyped} />
        <Button
          label={t('gymAdd')}
          onPress={() => value !== undefined && onAdd(value)}
          modifiers={[buttonStyle('borderless'), disabled(value === undefined || problem !== undefined), accessibilityLabel(`${t('gymAdd')}, ${name}`)]}
        />
      </HStack>
      {problem ? <Problem>{problem}</Problem> : null}
    </>
  );
}
