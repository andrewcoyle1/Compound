import { BottomSheet, Button, Group, HStack, Image, Link, List, NavigationStack, Section, Spacer, Text, Toolbar, ToolbarItem, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityHint,
  accessibilityLabel,
  buttonStyle,
  font,
  foregroundStyle,
  frame,
  lineLimit,
  multilineTextAlignment,
  navigationBarTitleDisplayMode,
  navigationTitle,
  presentationDetents,
  presentationDragIndicator,
  textSelection,
  truncationMode,
} from '@expo/ui/swift-ui/modifiers';
import { type ReactNode, useState } from 'react';

import { Symbol } from '@/design/symbols';
import { Colors, IconSize, Ink, Spacing, Type } from '@/design/tokens';
import { t } from '@/l10n';

import { type Citation, citationLinkText, citationUrl } from './citations';
import { type Method, type MethodId, methods } from './methods';

/** The ⓘ beside a calculated figure. It opens how the figure is worked out, its limits and its sources. */
export function MethodInfoButton({ method, startsOpen = false }: { method: MethodId; startsOpen?: boolean }) {
  const [isPresented, setIsPresented] = useState(startsOpen);
  const info: Method = methods[method];
  return (
    <BottomSheet
      isPresented={isPresented}
      onIsPresentedChange={setIsPresented}
      anchor={
        <Button
          onPress={() => setIsPresented(true)}
          modifiers={[
            buttonStyle('borderless'),
            accessibilityLabel(t('methodInfoButtonLabel', { title: t(info.title) })),
            accessibilityHint(t('methodInfoButtonHint')),
          ]}>
          <Image systemName={Symbol.info} modifiers={[font({ size: IconSize.small }), foregroundStyle(Colors.accent)]} />
        </Button>
      }>
      <MethodInfoDetents>
        <MethodInfoSheet info={info} onClose={() => setIsPresented(false)} />
      </MethodInfoDetents>
    </BottomSheet>
  );
}

/** The same sheet, opened by something else. */
export function MethodInfo({ method, onClose }: { method: MethodId | undefined; onClose: () => void }) {
  // Kept while the sheet leaves, so it doesn't empty on its way out.
  const [shown, setShown] = useState(method);
  if (method && method !== shown) setShown(method);
  return (
    <BottomSheet isPresented={method !== undefined} onIsPresentedChange={(isPresented) => !isPresented && onClose()}>
      <MethodInfoDetents>{shown ? <MethodInfoSheet info={methods[shown]} onClose={onClose} /> : null}</MethodInfoDetents>
    </BottomSheet>
  );
}

const MethodInfoDetents = ({ children }: { children: ReactNode }) => (
  <Group modifiers={[presentationDetents(['medium', 'large']), presentationDragIndicator('visible')]}>{children}</Group>
);

/** A section header with the method's button at its trailing edge. */
export function MethodInfoHeader({ title, method }: { title: string; method: MethodId }) {
  return (
    <HStack spacing={Spacing.xs}>
      <Text>{title}</Text>
      <Spacer />
      <MethodInfoButton method={method} />
    </HStack>
  );
}

function MethodInfoSheet({ info, onClose }: { info: Method; onClose: () => void }) {
  return (
    <NavigationStack>
      <Toolbar modifiers={[navigationTitle(t(info.title)), navigationBarTitleDisplayMode('inline')]}>
        <List>
          <Section>
            <Text modifiers={[Type.rowDetail]}>{t(info.summary)}</Text>
          </Section>
          <Section title={t('methodInfoFormula')}>
            <Text modifiers={[Type.formula, textSelection(true)]}>{info.formula}</Text>
          </Section>
          <Section title={t('methodInfoLimitations')}>
            <Text modifiers={[Type.rowDetail]}>{t(info.limitations)}</Text>
          </Section>
          {info.ownChoices ? (
            <Section title={t('methodInfoOwnChoices')}>
              <Text modifiers={[Type.rowDetail]}>{t(info.ownChoices)}</Text>
            </Section>
          ) : null}
          <Section title={t('methodInfoSources')}>
            {info.citations.map((citation) => (
              <CitationRow key={citation.reference} citation={citation} />
            ))}
          </Section>
        </List>
        <Toolbar.Content>
          <ToolbarItem placement="cancellationAction">
            <Button role="close" onPress={onClose} />
          </ToolbarItem>
        </Toolbar.Content>
      </Toolbar>
    </NavigationStack>
  );
}

function CitationRow({ citation }: { citation: Citation }) {
  const url = citationUrl(citation);
  const content = (
    <VStack
      alignment="leading"
      spacing={Spacing.xxs}
      modifiers={[multilineTextAlignment('leading'), frame({ maxWidth: Infinity, alignment: 'leading' })]}>
      <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.primary)]}>{citation.reference}</Text>
      {citation.unreviewed ? <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t('methodInfoNotPeerReviewed')}</Text> : null}
      {url ? (
        <Text modifiers={[Type.label, foregroundStyle(Colors.accent), lineLimit(1), truncationMode('middle')]}>{citationLinkText(citation)}</Text>
      ) : null}
    </VStack>
  );
  return url ? <Link destination={url}>{content}</Link> : content;
}
