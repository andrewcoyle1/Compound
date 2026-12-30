import {
  BottomSheet, Button, ContentUnavailableView, ContextMenu, HStack, List, Section, Spacer, SwipeActions, Text, Toolbar, ToolbarItem, VStack, useNativeState,
} from '@expo/ui/swift-ui';
import {
  accessibilityLabel, buttonStyle, contentShape, foregroundStyle, frame, labelStyle, lineLimit, navigationBarTitleDisplayMode, navigationTitle, scrollDismissesKeyboard,
  scrollIndicators, searchable, shapes, tint,
} from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { type ReactElement, memo, useDeferredValue, useRef, useState } from 'react';

import { confirmed } from '@/confirm';
import { newId } from '@/data/newId';
import { reportError } from '@/data/store';
import { BundledImage, CallToActionButton, Glyph, LoadingView } from '@/design/components';
import { equipmentPicture } from '@/design/equipmentPictures';
import { PhotoSection } from '@/design/PhotoSection';
import { SegmentedChoice, Switch } from '@/design/rows';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Spacing, Type } from '@/design/tokens';
import { FootButton } from '@/design/views';
import { t } from '@/l10n';
import type { GymProfile } from '@/models/gym';
import type { EquipmentRef } from '@/models/training';
import { useNavigation } from '@/navigation';
import { tellFailure } from '@/tellFailure';
import { failureAdvice, useUpload } from '@/useUpload';

import { type GymItem, type GymList, type MachineList, addingMachine, deletingMachine, duplicatingMachine, gymLists, isCustom, isMachineList, isStackList, isWeightList, settingActive, visibleItems } from './gym';
import { NameSection } from './GymSheet';
import { editNames, itemDetail, sectionNames } from './gymText';
import { AccessorySheet, AddMachineSheet, PlateLoadedSheet } from './MachineSheets';
import { type ChangeGym, useGymEditor } from './useGyms';

type Opened = { sheet: 'addMachine' } | { sheet: 'plateLoaded' | 'accessory'; id: string };

type GymScreenProps = { gymId: string; isNew?: boolean; /** Only this equipment, under a title of its own. */ only?: { title: string; equipment: readonly EquipmentRef[] }; /** Onboarding's step: what comes above the name, and what moves on. */ step?: { intro: ReactElement; title: string; onContinue: (gym: GymProfile) => void } };

/** A gym's name, and what it has. Every change is kept as it is made. */
export function GymScreen({ gymId, isNew = false, only, step }: GymScreenProps) {
  const { gym, isLoading, change } = useGymEditor(gymId);
  const { push } = useNavigation();
  const [isPresented, setIsPresented] = useState(false);
  // Outlives the sheet's closing, so it doesn't empty on its way out.
  const [opened, setOpened] = useState<Opened>({ sheet: 'addMachine' });
  const afterClose = useRef<() => void>(undefined);
  const present = (sheet: Opened) => {
    setOpened(sheet);
    setIsPresented(true);
  };
  const close = () => setIsPresented(false);
  const edit = (list: GymList, id: string) => {
    if (list === 'plateLoadedMachines') present({ sheet: 'plateLoaded', id });
    else if (list === 'loadableAccessoryEquipment') present({ sheet: 'accessory', id });
    else if (isWeightList(list) || isStackList(list)) push({ screen: 'gymEquipment', gymId, list, itemId: id });
  };

  if (!gym) {
    return (
      <Toolbar modifiers={[navigationTitle(t('gymProfilesTitle')), navigationBarTitleDisplayMode('inline')]}>
        {isLoading ? <LoadingView /> : <ContentUnavailableView title={t('gymNoProfiles')} systemImage={Symbol.gym} />}
      </Toolbar>
    );
  }
  const sheet = () => {
    switch (opened.sheet) {
      case 'addMachine':
        return (
          <AddMachineSheet
            onClose={close}
            onAdd={(list, machine) => {
              const id = newId();
              change((current) => addingMachine(current, list, { ...machine, id }));
              // Its own weights are the next thing to set.
              afterClose.current = () => edit(list, id);
              close();
            }}
          />
        );
      case 'plateLoaded':
        return <PlateLoadedSheet key={opened.id} gym={gym} id={opened.id} change={change} onClose={close} />;
      case 'accessory':
        return <AccessorySheet key={opened.id} gym={gym} id={opened.id} change={change} onClose={close} />;
    }
  };
  return (
    <BottomSheet
      isPresented={isPresented}
      onIsPresentedChange={setIsPresented}
      onDismiss={() => {
        afterClose.current?.();
        afterClose.current = undefined;
      }}
      anchor={
        <Toolbar modifiers={[navigationTitle(only?.title ?? step?.title ?? (gym.name.trim() || t('onboardingUntitledGym'))), navigationBarTitleDisplayMode(step ? 'large' : 'inline')]}>
          {only ? (
            <List>
              <EquipmentSections gym={gym} only={only.equipment} empty={<ContentUnavailableView title={t('equipmentNotInGym')} systemImage={Symbol.equipment} />} change={change} onEdit={edit} />
            </List>
          ) : (
            <FootButton button={step && <CallToActionButton label={t('onboardingContinue')} onPress={() => step.onContinue(gym)} />}>
              <Equipment gym={gym} isNew={isNew} intro={step?.intro} change={change} onEdit={edit} />
            </FootButton>
          )}
          {only ? null : (
            <Toolbar.Content>
              <ToolbarItem placement="topBarTrailing">
                <Button label={t('gymAddMachine')} systemImage={Symbol.add} onPress={() => present({ sheet: 'addMachine' })} modifiers={[labelStyle('iconOnly')]} />
              </ToolbarItem>
            </Toolbar.Content>
          )}
        </Toolbar>
      }>
      {sheet()}
    </BottomSheet>
  );
}

type EquipmentProps = { gym: GymProfile; change: ChangeGym; onEdit: (list: GymList, id: string) => void };

function Equipment({ gym, isNew, intro, change, onEdit }: EquipmentProps & { isNew: boolean; intro?: ReactElement }) {
  const text = useNativeState('');
  const [typed, setTyped] = useState('');
  const query = useDeferredValue(typed.trim());
  const [filter, setFilter] = useState<'all' | 'selected'>('all');
  const { isUploading, upload } = useUpload();
  const setPhoto = async (uri: string) => {
    try {
      const imageUrl = await upload(uri, `users/${gym.authorId}/gymProfiles/${gym.id}`);
      change((current) => ({ ...current, imageUrl }));
    } catch (error) {
      reportError('Could not upload the picture of a gym', error);
      tellFailure(t('progressPhotosAddFailed'), failureAdvice(error, t('gymTryAgain')));
    }
  };
  return (
    <List
      modifiers={[
        scrollIndicators('hidden'),
        scrollDismissesKeyboard('interactively'),
        searchable(text, { placement: 'navigationBarDrawer', prompt: t('gymFilterByName'), onChange: setTyped }),
      ]}>
      {query ? null : (
        <>
          {intro}
          <PhotoSection
            url={gym.imageUrl}
            use="wide"
            add={t('gymAddPhoto')}
            change={t(isUploading ? 'progressPhotosUploading' : 'gymChangePhoto')}
            isDisabled={isUploading}
            onChange={(uri) => void setPhoto(uri)}
          />
          <NameSection name={gym.name} placeholder={t('onboardingUntitledGym')} autoFocus={isNew} onChange={(name) => change((current) => ({ ...current, name }))} />
        </>
      )}
      <Section
        header={
          <HStack>
            <Text modifiers={[Type.sectionTitle, foregroundStyle(Ink.primary)]}>{t('gymEquipment')}</Text>
            <Spacer />
            <SegmentedChoice options={{ all: t('gymFilterAll'), selected: t('gymFilterSelected') }} selected={filter} onChange={setFilter} />
          </HStack>
        }>
        {null}
      </Section>
      <EquipmentSections
        gym={gym}
        query={query}
        selectedOnly={filter === 'selected'}
        empty={
          query ? (
            <ContentUnavailableView title={t('searchNoResults', { query })} systemImage={Symbol.search} description={t('searchNoResultsMessage')} />
          ) : (
            <ContentUnavailableView title={t('gymNothingSelected')} systemImage={Symbol.equipment} description={t('gymNothingSelectedMessage')} />
          )
        }
        change={change}
        onEdit={onEdit}
      />
    </List>
  );
}

/** The gym's equipment by kind, or `empty` when there is none to show. */
function EquipmentSections({ gym, change, onEdit, empty, ...shown }: EquipmentProps & NonNullable<Parameters<typeof visibleItems>[2]> & { empty: ReactElement }) {
  const sections = gymLists.map((list) => ({ list, items: visibleItems(gym, list, shown) })).filter(({ items }) => items.length > 0);
  if (sections.length === 0) return <Section>{empty}</Section>;
  return sections.map(({ list, items }) => (
    <Section key={list} title={t(sectionNames[list])}>
      {items.map((item) => (
        <EquipmentRow key={item.id} list={list} item={item} detail={itemDetail(gym, list, item.id)} change={change} onEdit={onEdit} />
      ))}
    </Section>
  ));
}

type EquipmentRowProps = { list: GymList; item: GymItem; detail?: string; change: ChangeGym; onEdit: (list: GymList, id: string) => void };

/** One piece of equipment: what there is of it, a way to change that, and whether the gym has it. */
function EquipmentRow({ list, item, detail, change, onEdit }: EquipmentRowProps) {
  const row = <EquipmentContent list={list} item={item} detail={detail} change={change} onEdit={onEdit} />;
  if (!isMachineList(list)) return row;
  const machines = list as MachineList;
  const remove = async () => {
    if (await confirmed(t('gymDeleteMachineTitle'), t('gymDeleteMachineMessage', { name: item.name }), t('gymDelete'))) {
      change((gym) => deletingMachine(gym, machines, item.id));
    }
  };
  const duplicate = () => {
    change((gym) => duplicatingMachine(gym, machines, item.id, { newId, numbered: (name, number) => t('gymNumberedName', { name, number }) }));
    void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
  };
  // One set of actions, so the swipe and the context menu offer the same.
  const actions = (
    <>
      <Button label={t('gymDuplicate')} systemImage={Symbol.duplicate} onPress={duplicate} modifiers={[tint(Colors.metric.calories)]} />
      {isCustom(list, item.id) ? <Button label={t('gymDelete')} systemImage={Symbol.delete} role="destructive" onPress={() => void remove()} /> : null}
    </>
  );
  return (
    <SwipeActions>
      <ContextMenu>
        <ContextMenu.Trigger>{row}</ContextMenu.Trigger>
        <ContextMenu.Items>{actions}</ContextMenu.Items>
      </ContextMenu>
      <SwipeActions.Actions edge="trailing" allowsFullSwipe={false}>
        {actions}
      </SwipeActions.Actions>
    </SwipeActions>
  );
}

const EquipmentContent = memo(function EquipmentContent({ list, item, detail, change, onEdit }: EquipmentRowProps) {
  const picture = equipmentPicture(item.imageName);
  const side = frame({ width: ControlSize.thumbnail, height: ControlSize.thumbnail });
  const editName = editNames[list];
  return (
    <HStack spacing={Spacing.m}>
      {picture ? <BundledImage source={picture} modifiers={[side]} /> : (
        <HStack modifiers={[side]}>
          <Glyph name={Symbol.equipment} style={Ink.tertiary} />
        </HStack>
      )}
      <VStack alignment="leading" spacing={Spacing.xxs} modifiers={[frame({ maxWidth: Infinity, alignment: 'leading' })]}>
        <Text modifiers={[Type.rowTitle]}>{item.name}</Text>
        {detail ? <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), lineLimit(2)]}>{detail}</Text> : null}
        {editName ? (
          <Button onPress={() => onEdit(list, item.id)} modifiers={[buttonStyle('borderless'), accessibilityLabel(`${t(editName)}, ${item.name}`)]}>
            <Text modifiers={[Type.rowDetailStrong, foregroundStyle(Colors.accent), frame({ minHeight: ControlSize.row }), contentShape(shapes.rectangle())]}>{t(editName)}</Text>
          </Button>
        ) : null}
      </VStack>
      <Switch label={item.name} isOn={item.isActive} onChange={(isOn) => change((gym) => settingActive(gym, list, item.id, isOn))} isBare />
    </HStack>
  );
});
