import {
  Button, ContentUnavailableView, ContextMenu, HStack, LazyVStack, Menu, Overlay, ProgressView, ScrollView, Section, Text, Toolbar, ToolbarItem, VStack,
} from '@expo/ui/swift-ui';
import {
  accessibilityAddTraits, accessibilityElement, accessibilityLabel, background, buttonStyle, disabled, foregroundStyle, frame, labelStyle, navigationBarTitleDisplayMode, navigationTitle,
  padding, shapes,
} from '@expo/ui/swift-ui/modifiers';
import { useState } from 'react';

import { LoadFailure } from '@/data/LoadFailure';
import { useUserData, valueOf } from '@/data/LiveProvider';
import { startOfDay } from '@/day';
import { LoadingView } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Radius, Spacing, Type } from '@/design/tokens';
import { PhotoGrid } from '@/design/views';
import * as format from '@/format';
import { t } from '@/l10n';
import type { ProgressPhoto } from '@/models/user';
import { useNavigation } from '@/navigation';

import { BodyPhoto } from './BodyPhoto';
import { caption, comparison, photoDays, picking, poseNames } from './progressPhotos';
import { useProgressPhotos } from './useProgressPhotos';

/** The user's photos of themselves, by day. Two can be picked to compare. */
export function ProgressPhotosScreen() {
  const { profile } = useUserData();
  const { push } = useNavigation();
  const { live, isUploading, take, choose, remove } = useProgressPhotos();
  const [picked, setPicked] = useState<string[]>([]);
  const photos = valueOf(live) ?? [];
  const pair = comparison(photos, picked);
  const chosen = photos.filter(({ id }) => picked.includes(id));
  const only = chosen.length === 1 ? chosen[0] : undefined;
  const unit = profile.submittedWeightUnitPreference ?? 'kilograms';

  const choices = (
    <>
      <Section>
        <Button label={t('progressPhotosTakeFront')} systemImage={Symbol.camera} onPress={() => void take('front')} />
        <Button label={t('progressPhotosTakeSide')} systemImage={Symbol.camera} onPress={() => void take('side')} />
        <Button label={t('progressPhotosTakeBack')} systemImage={Symbol.camera} onPress={() => void take('back')} />
      </Section>
      <Button label={t('progressPhotosChooseFromLibrary')} systemImage={Symbol.photo} onPress={() => void choose()} />
    </>
  );
  const content = () => {
    if (live.status === 'loading') return <LoadingView />;
    if (live.status === 'failed') return <LoadFailure title={t('progressLoadFailure')} />;
    if (photos.length === 0) {
      return (
        <ContentUnavailableView
          title={t('progressPhotosEmptyTitle')}
          systemImage={Symbol.camera}
          description={t('progressPhotosEmptyMessage')}
          // The same choices as the + menu, so an empty screen is no dead end.
          actions={
            <Menu label={<Text modifiers={[foregroundStyle(Colors.onAccent)]}>{t('progressPhotosAdd')}</Text>} modifiers={[buttonStyle('borderedProminent'), disabled(isUploading)]}>
              {choices}
            </Menu>
          }
        />
      );
    }
    return (
      <ScrollView>
        <LazyVStack alignment="leading" spacing={Spacing.xl} modifiers={[padding({ all: Spacing.l })]}>
          <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{t('progressPhotosSelectHint')}</Text>
          {photoDays(photos).map(({ day, photos: taken }) => (
            <VStack key={day} alignment="leading" spacing={Spacing.s}>
              <Text modifiers={[Type.sectionTitle]}>{format.fullDate(startOfDay(day))}</Text>
              <PhotoGrid>
                {taken.map((photo) => (
                  <Cell
                    key={photo.id}
                    photo={photo}
                    name={t('progressPhotoLabel', { pose: t(poseNames[photo.pose]), caption: caption(photo, unit) })}
                    isPicked={picked.includes(photo.id)}
                    onPick={() => setPicked((current) => picking(current.filter((id) => photos.some((one) => one.id === id)), photo.id))}
                    onRemove={() => void remove(photo)}
                  />
                ))}
              </PhotoGrid>
            </VStack>
          ))}
        </LazyVStack>
      </ScrollView>
    );
  };

  return (
    <Toolbar modifiers={[navigationTitle(t('progressPhotosTitle')), navigationBarTitleDisplayMode('inline')]}>
      <Overlay>
        {content()}
        <Overlay.Content>
          {isUploading ? (
            <VStack spacing={Spacing.s} modifiers={[padding({ all: Spacing.l }), background(Colors.surface, shapes.roundedRectangle({ cornerRadius: Radius.l })), accessibilityElement('combine')]}>
              <ProgressView />
              <Text>{t('progressPhotosUploading')}</Text>
            </VStack>
          ) : null}
        </Overlay.Content>
      </Overlay>
      <Toolbar.Content>
        <ToolbarItem placement="topBarTrailing">
          <Menu label={t('progressPhotosAdd')} systemImage={Symbol.add} modifiers={[labelStyle('iconOnly'), disabled(isUploading)]}>
            {choices}
          </Menu>
        </ToolbarItem>
        {photos.length > 0 ? (
          <ToolbarItem placement="topBarTrailing">
            <Button label={t('progressPhotosDelete')} systemImage={Symbol.delete} role="destructive" onPress={() => only && void remove(only)} modifiers={[labelStyle('iconOnly'), disabled(!only)]} />
          </ToolbarItem>
        ) : null}
        {photos.length > 0 ? (
          <ToolbarItem placement="topBarTrailing">
            <Button label={t('progressPhotosCompare')} onPress={() => pair && push({ screen: 'comparePhotos', before: pair[0].id, after: pair[1].id })} modifiers={[disabled(!pair)]} />
          </ToolbarItem>
        ) : null}
      </Toolbar.Content>
    </Toolbar>
  );
}

type CellProps = { photo: ProgressPhoto; name: string; isPicked: boolean; onPick: () => void; onRemove: () => void };

const Cell = ({ photo, name, isPicked, onPick, onRemove }: CellProps) => (
  <ContextMenu>
    <ContextMenu.Trigger>
      <Button onPress={onPick} modifiers={[buttonStyle('plain'), accessibilityLabel(name), accessibilityAddTraits(isPicked ? ['isSelected'] : [])]}>
        <BodyPhoto photo={photo} isPicked={isPicked}>
          <HStack modifiers={[frame({ maxWidth: Infinity, maxHeight: Infinity, alignment: 'bottomLeading' }), padding({ all: Spacing.s })]}>
            <Text modifiers={[Type.labelStrong, padding({ horizontal: Spacing.s, vertical: Spacing.xxs }), background({ type: 'material', material: 'ultraThin' }, shapes.capsule())]}>{t(poseNames[photo.pose])}</Text>
          </HStack>
        </BodyPhoto>
      </Button>
    </ContextMenu.Trigger>
    <ContextMenu.Items>
      <Button label={t('progressPhotosDelete')} systemImage={Symbol.delete} role="destructive" onPress={onRemove} />
    </ContextMenu.Items>
  </ContextMenu>
);
