import { BottomSheet, Button, ContentUnavailableView, DisclosureGroup, Group, HStack, Label, List, Section, Text, TextField, Toolbar, ToolbarItem, VStack, ZStack, useNativeState } from '@expo/ui/swift-ui';
import {
  accessibilityLabel, autocorrectionDisabled, foregroundStyle, frame, keyboardType, multilineTextAlignment, navigationBarTitleDisplayMode, navigationTitle, presentationDetents,
  scrollDismissesKeyboard, textInputAutocapitalization, tint,
} from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { type ReactElement, type ReactNode, useRef, useState } from 'react';
import { Linking } from 'react-native';

import { confirmed } from '@/confirm';
import { useUserData } from '@/data/LiveProvider';
import { track } from '@/data/analytics';
import { newId } from '@/data/newId';
import { paths } from '@/data/sources';
import { reportError } from '@/data/store';
import { CallToActionButton, QuietButton } from '@/design/components';
import { NumberField, RequiredHeader } from '@/design/fields';
import { PhotoSection } from '@/design/PhotoSection';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Spacing, Type } from '@/design/tokens';
import { FootButton, FoodScannerView, type ScannerStatus, SheetLock } from '@/design/views';
import { formatNumber, locale, t } from '@/l10n';
import { type Food, food } from '@/models/nutrition';
import { PathStack, SheetPage, usePath } from '@/navigation';
import { tellFailure } from '@/tellFailure';
import { failureAdvice, useUpload } from '@/useUpload';

import { type FoodForm, type FoodStep, createdFood, emptyFood, hasFoodChanges, isStepDone, nutrientGroups, nutrientUnit } from './createFood';
import { enteredAmount } from './logMeal';

type CreateFoodProps = {
  onClose: () => void;
  /** Offers to put the new food on a plate or in a recipe as well. */
  onAdd?: (food: Food) => void;
};

/** Makes a food over the view given as `children`. */
export function CreateFoodSheet({ isPresented, children, ...flow }: CreateFoodProps & { isPresented: boolean; children: ReactNode }) {
  return (
    <BottomSheet isPresented={isPresented} onIsPresentedChange={(isOpen) => !isOpen && flow.onClose()} anchor={children}>
      <Group modifiers={[presentationDetents(['large']), tint(Colors.accent)]}>
        <CreateFood {...flow} />
      </Group>
    </BottomSheet>
  );
}

type StepProps = { form: FoodForm; onChange: (change: Partial<FoodForm>) => void };

/** Three steps: what it is called, the serving its figures are for, and the figures. */
function CreateFood({ onClose, onAdd }: CreateFoodProps) {
  const { uid, store } = useUserData();
  const [form, setForm] = useState(() => emptyFood(t('createFoodPortion')));
  const path = usePath<Exclude<FoodStep, 'name'>>();
  const isSaving = useRef(false);
  const { isUploading, upload } = useUpload();
  const step: StepProps = { form, onChange: (change) => setForm((current) => ({ ...current, ...change })) };

  const close = async () => {
    if (!hasFoodChanges(form) || (await confirmed(t('createFoodDiscardTitle'), undefined, t('createFoodDiscard')))) onClose();
  };

  const create = async (use?: (food: Food) => void) => {
    if (!isStepDone('facts', form) || isSaving.current) return;
    isSaving.current = true;
    try {
      const id = newId();
      const imageUrl = await upload(form.photo, `ingredient_templates/${id}`);
      const made = createdFood(form, { id, uid, now: new Date(), imageUrl });
      if (!made) return;
      await store.merge(`${paths.foods(uid)}/${made.ingredientId}`, food.encode(made));
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      track('FoodDefinitionView_CreateFood_Success');
      use?.(made);
      onClose();
    } catch (error) {
      reportError('Could not create a food', error);
      tellFailure(t('createFoodFailed'), failureAdvice(error, t('mealDetailTryAgain')));
    } finally {
      isSaving.current = false;
    }
  };

  const next = (from: FoodStep, to: Exclude<FoodStep, 'name'>) => (
    <CallToActionButton label={t('createFoodNext')} isDisabled={!isStepDone(from, form)} onPress={() => path.push(to)} />
  );
  const isReady = isStepDone('facts', form) && !isUploading;
  const createLabel = isUploading ? t('progressPhotosUploading') : t('createFoodCreate');

  return (
    <SheetLock isLocked={hasFoodChanges(form)}>
      <PathStack
        path={path}
        render={(pushed) =>
          pushed === 'serving' ? (
            <StepScreen button={next('serving', 'facts')}>
              <ServingStep {...step} />
            </StepScreen>
          ) : (
            <StepScreen
              button={
                onAdd ? (
                  <HStack spacing={Spacing.m}>
                    <CallToActionButton label={createLabel} isPrimary={false} isDisabled={!isReady} onPress={() => void create()} />
                    <CallToActionButton label={t('createFoodCreateAndAdd')} isDisabled={!isReady} onPress={() => void create(onAdd)} />
                  </HStack>
                ) : (
                  <CallToActionButton label={createLabel} isDisabled={!isReady} onPress={() => void create()} />
                )
              }>
              <FactsStep {...step} />
            </StepScreen>
          )
        }>
        <StepScreen button={next('name', 'serving')} onClose={() => void close()}>
          <NameStep {...step} />
        </StepScreen>
      </PathStack>
    </SheetLock>
  );
}

function StepScreen({ button, onClose, children }: { button: ReactElement; onClose?: () => void; children: ReactNode }) {
  return (
    <Toolbar modifiers={[navigationTitle(t('createFoodTitle')), navigationBarTitleDisplayMode('inline')]}>
      <FootButton button={button}>
        <List modifiers={[scrollDismissesKeyboard('interactively')]}>{children}</List>
      </FootButton>
      {onClose ? (
        <Toolbar.Content>
          <ToolbarItem placement="cancellationAction">
            <Button role="close" onPress={onClose} />
          </ToolbarItem>
        </Toolbar.Content>
      ) : null}
    </Toolbar>
  );
}

function NameStep({ form, onChange }: StepProps) {
  const barcode = useNativeState('');
  const [isScanning, setIsScanning] = useState(false);
  return (
    <>
      <PhotoSection url={form.photo} use="square" onChange={(photo) => onChange({ photo })} onRemove={() => onChange({ photo: undefined })} />
      <Section header={<RequiredHeader title={t('createFoodName')} />}>
        <TextField placeholder={t('createFoodNamePrompt')} onTextChange={(name) => onChange({ name })} modifiers={[textInputAutocapitalization('words'), accessibilityLabel(t('createFoodName'))]} />
      </Section>
      <Section title={t('createFoodBrand')}>
        <TextField placeholder={t('createFoodNamePrompt')} onTextChange={(brand) => onChange({ brand })} modifiers={[textInputAutocapitalization('words'), accessibilityLabel(t('createFoodBrand'))]} />
      </Section>
      <Section title={t('createFoodBarcode')}>
        <TextField text={barcode} placeholder={t('createFoodBarcodePrompt')} onTextChange={(typed) => onChange({ barcode: typed })} modifiers={[keyboardType('numeric'), accessibilityLabel(t('createFoodBarcode'))]} />
        <BottomSheet
          isPresented={isScanning}
          onIsPresentedChange={setIsScanning}
          anchor={<Button label={t('createFoodScanBarcode')} systemImage={Symbol.barcode} onPress={() => setIsScanning(true)} />}>
          <Group modifiers={[presentationDetents(['medium']), tint(Colors.accent)]}>
            <ScanBarcode
              onClose={() => setIsScanning(false)}
              onScan={(code) => {
                barcode.value = code;
                onChange({ barcode: code });
                setIsScanning(false);
              }}
            />
          </Group>
        </BottomSheet>
      </Section>
    </>
  );
}

/** Reads a barcode into the form. Without a camera it can still be typed there. */
function ScanBarcode({ onClose, onScan }: { onClose: () => void; onScan: (code: string) => void }) {
  const [camera, setCamera] = useState<ScannerStatus>();
  return (
    <SheetPage title={t('createFoodScanBarcode')} onClose={onClose}>
      <ZStack modifiers={[frame({ maxWidth: Infinity, maxHeight: Infinity })]}>
        <FoodScannerView mode="barcode" isScanning isTorchOn={false} onRead={onScan} onStatusChange={setCamera} />
        {camera === 'denied' || camera === 'unavailable' ? (
          <ContentUnavailableView
            title={t(camera === 'denied' ? 'aiScanCameraOffTitle' : 'aiScanCameraUnavailableTitle')}
            systemImage={Symbol.barcode}
            actions={camera === 'denied' ? <QuietButton label={t('labelOpenSettings')} onPress={() => void Linking.openSettings()} /> : undefined}
          />
        ) : null}
      </ZStack>
    </SheetPage>
  );
}

function ServingStep({ form, onChange }: StepProps) {
  const portionName = useNativeState(form.portionName);
  return (
    <>
      <Section title={t('createFoodServingHeader')} footer={<Text>{t('createFoodServingFooter')}</Text>}>
        <NumberField
          name={t('createFoodServingWeight')}
          placeholder={t('createFoodServingWeightPrompt')}
          typed={form.servingWeight}
          onTextChange={(servingWeight) => onChange({ servingWeight })}
          unit="g"
        />
        <NumberField name={t('createFoodPortionQuantity')} placeholder="1" typed={form.portionSize} onTextChange={(portionSize) => onChange({ portionSize })} />
        <HStack spacing={Spacing.s}>
          <Text>{t('createFoodPortionName')}</Text>
          <TextField
            text={portionName}
            placeholder={t('createFoodPortion')}
            onTextChange={(typed) => onChange({ portionName: typed })}
            modifiers={[multilineTextAlignment('trailing'), textInputAutocapitalization('never'), autocorrectionDisabled(), accessibilityLabel(t('createFoodPortionName'))]}
          />
        </HStack>
      </Section>
      <Section>
        <Label title={t('createFoodServingInfo')} systemImage={Symbol.info} modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]} />
      </Section>
    </>
  );
}

function FactsStep({ form, onChange }: StepProps) {
  const [open, setOpen] = useState<string[]>(['createFoodMacros']);
  /** What is typed into two fields before a render must both be kept. */
  const nutrients = useRef(form.nutrients);
  return nutrientGroups.map(({ title, fields }) => {
    const isMacros = title === 'createFoodMacros';
    return (
      <Section
        key={title}
        header={
          isMacros ? (
            <VStack alignment="leading">
              <Text>{t('createFoodFactsHeader', { option: t('createFoodServing').toLocaleLowerCase(locale) })}</Text>
              <Text modifiers={[Type.label]}>{t('createFoodServingSize', { size: formatNumber(enteredAmount(form.portionSize), 2), name: form.portionName.trim() })}</Text>
            </VStack>
          ) : undefined
        }>
        <DisclosureGroup
          label={t(title)}
          isExpanded={open.includes(title)}
          onIsExpandedChange={(isOpen) => setOpen((current) => (isOpen ? [...current, title] : current.filter((one) => one !== title)))}>
          {isMacros ? (
            <NumberField
              name={t('createFoodEnergy')}
              typed={form.energy}
              onTextChange={(energy) => onChange({ energy })}
              units={['kcal', 'kJ']}
              unit={form.energyUnit}
              onUnitChange={(energyUnit) => onChange({ energyUnit })}
            />
          ) : null}
          {fields.map(({ key, name }) => (
            <NumberField
              key={key}
              name={t(name)}
              typed={form.nutrients[key]}
              onTextChange={(typed) => {
                nutrients.current = { ...nutrients.current, [key]: typed };
                onChange({ nutrients: nutrients.current });
              }}
              unit={nutrientUnit(key)}
            />
          ))}
        </DisclosureGroup>
      </Section>
    );
  });
}
