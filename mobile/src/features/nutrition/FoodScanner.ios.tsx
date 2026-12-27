import { BottomSheet, Button, ContentUnavailableView, Group, HStack, Image, List, Picker, Section, Spacer, Text, TextField, VStack, ZStack, useNativeState } from '@expo/ui/swift-ui';
import {
  accessibilityLabel, background, buttonBorderShape, buttonStyle, fixedSize, foregroundStyle, frame, glassEffect, lineLimit, multilineTextAlignment, padding, pickerStyle, presentationDetents, tag, tint,
} from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { type ReactNode, useState } from 'react';
import { Alert, Linking } from 'react-native';

import { useUserData } from '@/data/LiveProvider';
import { track } from '@/data/analytics';
import { paths } from '@/data/sources';
import { reportError } from '@/data/store';
import { CallToActionButton } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Radius, Spacing, Type } from '@/design/tokens';
import { FootButton, FoodScannerView, type ScannerStatus, readText } from '@/design/views';
import * as format from '@/format';
import { t } from '@/l10n';
import { type Food, type NutrientKey, food as foodModel } from '@/models/nutrition';
import { SheetPage } from '@/navigation';
import { pickPhoto } from '@/photos';

import type { PickListProps } from './AddItemSheet';
import { nutrientGroups, nutrientUnit } from './createFood';
import { Problem, Waiting } from './EstimateSection';
import { FoodPickRow } from './FoodPickRow';
import { type Pick, addedCount } from './portions';
import { knownMacros } from './text';
import { useBarcode } from './useBarcode';
import { useLabel } from './useLabel';

type Mode = 'barcode' | 'label';
type FoodScannerProps = PickListProps & { foods: readonly Food[]; isCovered: boolean };

/** Finds a food by its barcode, or makes one of its nutrition label. Either can be typed in instead. */
export function FoodScanner({ foods, isCovered, onPress, ...list }: FoodScannerProps) {
  const { uid, store } = useUserData();
  const [mode, setMode] = useState<Mode>('barcode');
  const [camera, setCamera] = useState<{ status: ScannerStatus; hasTorch: boolean }>();
  const [isTorchOn, setIsTorchOn] = useState(false);
  /** The label text being typed or checked. */
  const [labelText, setLabelText] = useState('');
  const [isTyping, setIsTyping] = useState(false);
  const typeLabel = (text: string) => {
    setLabelText(text);
    setIsTyping(true);
  };
  const { lookup, lookUp, scanAgain: scanAnotherBarcode } = useBarcode(foods, (food) => {
    void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
    // Straight on to its amount. It stays listed here, with Scan Again, in case it is the wrong one.
    onPress({ of: 'food', food });
  });
  const label = useLabel();
  const isScanning = (mode === 'barcode' ? lookup : label.reading).status === 'scanning';

  const setModeTo = (next: Mode) => {
    setMode(next);
    scanAnotherBarcode();
    label.scanAgain();
  };

  const typeIn = () => {
    if (mode === 'label') return typeLabel('');
    const typed = 'code' in lookup ? lookup.code : undefined;
    Alert.prompt(
      t('addMealBarcodeEnter'),
      undefined,
      [
        { text: t('trackerCancel'), style: 'cancel' },
        {
          text: t('addMealBarcodeLookUp'),
          onPress: (code?: string) => {
            const digits = code?.replace(/\D/g, '');
            if (digits) void lookUp(digits);
          },
        },
      ],
      'plain-text',
      typed,
      'number-pad',
    );
  };

  const choosePhoto = async () => {
    const photo = await pickPhoto('library');
    if (photo.status === 'cancelled') return;
    const text = photo.status === 'picked' ? await readText(photo.uri).catch(() => '') : '';
    if (text) typeLabel(text);
    else Alert.alert(t('labelUnreadable'));
  };

  const use = async (food: Food) => {
    try {
      await store.merge(`${paths.foods(uid)}/${food.ingredientId}`, foodModel.encode(food));
    } catch (error) {
      reportError('Could not keep a food read from a label', error);
      return Alert.alert(t('labelSaveFailed'));
    }
    track('BarcodeScannerView_SaveIngredient_Success');
    label.scanAgain();
    onPress({ of: 'food', food });
  };

  const typeButton = <Button label={t(mode === 'barcode' ? 'addMealBarcodeEnter' : 'labelField')} onPress={typeIn} modifiers={[buttonStyle('bordered')]} />;
  const photoButton = mode === 'label' ? <Button label={t('labelChooseFromLibrary')} onPress={() => void choosePhoto()} modifiers={[buttonStyle('bordered')]} /> : null;

  const barcodeFoot =
    lookup.status === 'scanning' ? (
      camera?.status === 'ready' ? <Pill><Text>{t('addMealBarcodeHint')}</Text></Pill> : null
    ) : lookup.status === 'lookingUp' ? (
      <Pill>
        <Waiting text={t('addMealBarcodeLookingUp', { code: lookup.code })} />
      </Pill>
    ) : (
      <Card>
        {lookup.status === 'found' ? (
          <FoundFood {...list} pick={{ of: 'food', food: lookup.food }} onPress={onPress} />
        ) : (
          <Problem text={lookup.status === 'missing' ? t('addMealBarcodeNotFound') : lookup.status === 'offline' ? `${t('offlineTitle')}. ${t('offlineMessage')}` : t('addMealBarcodeUnavailable')} />
        )}
        <HStack spacing={Spacing.m}>
          <Button label={t('addMealBarcodeScanAgain')} onPress={scanAnotherBarcode} modifiers={[buttonStyle('bordered')]} />
          {lookup.status === 'found' ? null : lookup.status === 'missing' ? (
            typeButton
          ) : (
            <Button label={t('tryAgainButton')} onPress={() => void lookUp(lookup.code)} modifiers={[buttonStyle('bordered')]} />
          )}
        </HStack>
      </Card>
    );

  const { reading } = label;
  const labelFoot =
    reading.status === 'scanning' ? (
      camera?.status === 'ready' ? <Pill><Text>{t('labelHoldInFrame')}</Text></Pill> : null
    ) : reading.status === 'reading' ? (
      <Pill>
        <Waiting text={t('labelReading')} />
      </Pill>
    ) : reading.status === 'read' ? (
      <Card>
        <LabelFood food={reading.food} />
        <HStack spacing={Spacing.m}>
          <CallToActionButton label={t('labelScanAgain')} isPrimary={false} onPress={label.scanAgain} />
          <CallToActionButton label={t('labelUseFood')} onPress={() => void use(reading.food)} />
        </HStack>
      </Card>
    ) : (
      <Card>
        <Problem text={reading.status === 'offline' ? `${t('offlineTitle')}. ${t('offlineMessage')}` : t('labelFailed')} />
        <HStack spacing={Spacing.m}>
          <Button label={t('labelScanAgain')} onPress={label.scanAgain} modifiers={[buttonStyle('bordered')]} />
          <Button label={t('labelField')} onPress={() => typeLabel(reading.text)} modifiers={[buttonStyle('bordered')]} />
        </HStack>
      </Card>
    );

  return (
    <BottomSheet
      isPresented={isTyping}
      onIsPresentedChange={(isOpen) => !isOpen && setIsTyping(false)}
      anchor={
        <ZStack modifiers={[frame({ maxWidth: Infinity, maxHeight: Infinity })]}>
          <FoodScannerView
            mode={mode}
            isScanning={isScanning && !isCovered && !isTyping}
            isTorchOn={isTorchOn && isScanning && !isCovered}
            onRead={(text) => {
              // One can still be on its way as scanning stops.
              if (!isScanning) return;
              if (mode === 'barcode') void lookUp(text);
              else label.onSeen(text);
            }}
            onStatusChange={(status, hasTorch) => setCamera({ status, hasTorch })}
          />
          {camera && camera.status !== 'ready' && isScanning ? (
            <ContentUnavailableView
              modifiers={[background(Colors.canvas)]}
              title={t(camera.status === 'denied' ? 'aiScanCameraOffTitle' : 'aiScanCameraUnavailableTitle')}
              systemImage={mode === 'barcode' ? Symbol.barcode : Symbol.camera}
              description={
                mode === 'barcode'
                  ? t(camera.status === 'denied' ? 'addMealCameraDenied' : 'addMealCameraUnavailable')
                  : t(camera.status === 'denied' ? 'labelCameraOff' : 'labelCameraUnavailable')
              }
              actions={
                <VStack spacing={Spacing.m}>
                  {camera.status === 'denied' ? (
                    <Button label={t('labelOpenSettings')} onPress={() => void Linking.openSettings()} modifiers={[buttonStyle('borderedProminent'), foregroundStyle(Colors.onAccent)]} />
                  ) : null}
                  {typeButton}
                  {photoButton}
                </VStack>
              }
            />
          ) : null}
          <VStack modifiers={[padding({ all: Spacing.l })]}>
            <HStack spacing={Spacing.s}>
              <Picker label={t('labelScanningMode')} selection={mode} onSelectionChange={setModeTo} modifiers={[pickerStyle('segmented'), fixedSize()]}>
                <Text modifiers={[tag('barcode')]}>{t('addMealModeBarcode')}</Text>
                <Text modifiers={[tag('label')]}>{t('labelModeLabel')}</Text>
              </Picker>
              <Spacer />
              {camera?.status === 'ready' ? (
                <>
                  {mode === 'label' ? <RoundButton symbol={Symbol.photo} label={t('labelChooseFromLibrary')} onPress={() => void choosePhoto()} /> : null}
                  <RoundButton symbol={Symbol.typeIn} label={t(mode === 'barcode' ? 'addMealBarcodeEnter' : 'labelField')} onPress={typeIn} />
                  {camera.hasTorch ? (
                    <RoundButton symbol={isTorchOn ? Symbol.torchOn : Symbol.torchOff} label={t(isTorchOn ? 'torchTurnOff' : 'torchTurnOn')} onPress={() => setIsTorchOn(!isTorchOn)} />
                  ) : null}
                </>
              ) : null}
            </HStack>
            <Spacer />
            {mode === 'barcode' ? barcodeFoot : labelFoot}
          </VStack>
        </ZStack>
      }>
      <Group modifiers={[presentationDetents(['medium', 'large']), tint(Colors.accent)]}>
        <LabelText
          key={labelText}
          opensAt={labelText}
          onClose={() => setIsTyping(false)}
          onRead={(text) => {
            setIsTyping(false);
            void label.read(text);
          }}
        />
      </Group>
    </BottomSheet>
  );
}

const RoundButton = ({ symbol, label, onPress }: { symbol: (typeof Symbol)[keyof typeof Symbol]; label: string; onPress: () => void }) => (
  <Button onPress={onPress} modifiers={[buttonStyle('glass'), buttonBorderShape('circle'), accessibilityLabel(label)]}>
    <Image systemName={symbol} modifiers={[Type.rowTitle]} />
  </Button>
);

/** A line over the camera. */
const Pill = ({ children }: { children: ReactNode }) => (
  <HStack modifiers={[Type.rowDetail, padding({ horizontal: Spacing.xl, vertical: Spacing.m }), glassEffect({ shape: 'capsule' })]}>{children}</HStack>
);

const Card = ({ children }: { children: ReactNode }) => (
  <VStack alignment="leading" spacing={Spacing.l} modifiers={[padding({ all: Spacing.l }), frame({ maxWidth: Infinity, alignment: 'leading' }), glassEffect({ shape: 'roundedRectangle', cornerRadius: Radius.xl })]}>
    {children}
  </VStack>
);

const FoundFood = ({ pick, settings, items, onPress, onQuickAdd }: PickListProps & { pick: Pick }) => (
  <FoodPickRow pick={pick} settings={settings} added={addedCount(items, pick)} onPress={() => onPress(pick)} onQuickAdd={() => onQuickAdd(pick)} />
);

/** The other figures a label gives. */
const labelNutrients: readonly NutrientKey[] = ['fiber', 'sugar', 'fat_saturated', 'sodium_mg', 'potassium_mg', 'calcium_mg', 'iron_mg'];
const nutrientNames = new Map(nutrientGroups.flatMap(({ fields }) => fields.map(({ key, name }) => [key, name] as const)));

function LabelFood({ food }: { food: Food }) {
  const others = labelNutrients.flatMap((key) => {
    const amount = food.nutrients[key];
    const name = nutrientNames.get(key);
    return amount === undefined || !name ? [] : [`${t(name)}: ${format.nutrient(amount, nutrientUnit(key))}`];
  });
  return (
    <VStack alignment="leading" spacing={Spacing.xs}>
      <HStack alignment="firstTextBaseline">
        <Text modifiers={[Type.sectionTitle]}>{food.name}</Text>
        <Spacer />
        <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t(food.measurementMethod === 'volume' ? 'labelPer100ml' : 'labelPer100g')}</Text>
      </HStack>
      <Text modifiers={[Type.rowDetail]}>{knownMacros(food.nutrients)}</Text>
      {others.length > 0 ? <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), multilineTextAlignment('leading')]}>{others.join(' · ')}</Text> : null}
    </VStack>
  );
}

/** A label's text, typed or read from a photo, to check before it is sent. */
function LabelText({ opensAt, onClose, onRead }: { opensAt: string; onClose: () => void; onRead: (text: string) => void }) {
  const text = useNativeState(opensAt);
  const [typed, setTyped] = useState(opensAt);
  return (
    <SheetPage title={t('labelField')} onClose={onClose}>
      <FootButton button={<CallToActionButton label={t('labelParse')} isDisabled={!typed.trim()} onPress={() => onRead(typed.trim())} />}>
        <List>
          <Section footer={<Text>{t(opensAt ? 'labelCaptured' : 'labelScanHint')}</Text>}>
            <TextField text={text} axis="vertical" autoFocus={!opensAt} placeholder={t('labelField')} onTextChange={setTyped} modifiers={[lineLimit({ min: 4, max: 10 }), accessibilityLabel(t('labelField'))]} />
          </Section>
        </List>
      </FootButton>
    </SheetPage>
  );
}
