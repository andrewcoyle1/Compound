import { Button, ContentUnavailableView, Divider, HStack, Image, List, Menu, RNHostView, Section, Spacer, Text, Toolbar, ToolbarItem, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityAddTraits, accessibilityElement, accessibilityHidden, background, buttonStyle, disabled, font, foregroundStyle, frame, labelStyle, listRowSeparator, multilineTextAlignment,
  navigationBarTitleDisplayMode, navigationTitle, padding, shapes, strokeBorder,
} from '@expo/ui/swift-ui/modifiers';
import { type ComponentType, useState } from 'react';
import type { CustomerInfo } from 'react-native-purchases';
import RevenueCatUI from 'react-native-purchases-ui';

import { type PaywallTest, paywallShown } from '@/data/abTests';
import type { Plan } from '@/data/purchases';
import { CallToActionButton, IconLine, LoadingView, bareRow, QuietButton } from '@/design/components';
import { AppMark } from '@/design/AppMark';
import { picked } from '@/design/picked';
import { Symbol } from '@/design/symbols';
import { Colors, IconSize, Ink, Radius, Spacing, Type } from '@/design/tokens';
import { FootButton, StorePlans } from '@/design/views';
import { useSession } from '@/features/auth/SessionProvider';
import { t } from '@/l10n';
import { useNavigation } from '@/navigation';
import { useLeaveSheet } from '@/leaveSheet';

import { FeatureRows } from './FeatureRows';
import { plansOnSale, priceOf, useDesignedPlans, usePlans, useStorePlans } from './usePlans';
import { useSignOut } from './useSignOut';

/**
 * The plans, buying one and restoring, on the paywall the user's test group gets. In a sheet, it closes once
 * there is a subscription. In onboarding the app moves on by itself, and the account and signing out are at
 * the top, so nobody is held here.
 */
export function PaywallScreen({ isOnboarding = false }: { isOnboarding?: boolean }) {
  const leave = useLeaveSheet();
  const { purchases, abTests } = useSession();
  const [shown] = useState(() => paywallShown(abTests, purchases));
  const Paywall = paywalls[shown];
  return (
    <Toolbar modifiers={[navigationTitle(''), navigationBarTitleDisplayMode('inline')]}>
      <Paywall onSubscribed={isOnboarding ? () => undefined : leave} />
      {isOnboarding ? (
        <Toolbar.Content>
          <ToolbarItem placement="topBarTrailing">
            <AccountMenu />
          </ToolbarItem>
        </Toolbar.Content>
      ) : null}
    </Toolbar>
  );
}

type PaywallProps = { onSubscribed: () => void };

const paywalls: Record<PaywallTest, ComponentType<PaywallProps>> = { custom: OwnPaywall, storeKit: StorePaywall, revenueCat: DesignedPaywall };

/** Compound's own. */
function OwnPaywall({ onSubscribed }: PaywallProps) {
  const { plans, selected, select, isPending, isBusy, load, subscribe, restore } = usePlans(onSubscribed);
  if (plans === undefined) return <LoadingView />;
  if (plans === 'failed' || !selected) {
    return (
      <ContentUnavailableView
        title={t('paywallLoadFailedTitle')}
        systemImage={Symbol.error}
        description={t(plans === 'failed' ? 'paywallLoadFailedMessage' : 'paywallNoProducts')}
        actions={<QuietButton label={t('tryAgainButton')} onPress={load} />}
      />
    );
  }
  return (
    <FootButton
      isBar
      button={
        <VStack spacing={Spacing.s} modifiers={[padding({ bottom: Spacing.xs })]}>
          {isPending ? <Pending /> : null}
          <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), multilineTextAlignment('center')]}>{t('paywallRenews', { price: priceOf(selected) })}</Text>
          <CallToActionButton label={t('paywallSubscribe')} isDisabled={isBusy} onPress={subscribe} />
          <SmallPrint isBusy={isBusy} onRestore={restore} />
        </VStack>
      }>
      <List>
        <Section>
          <VStack spacing={Spacing.s} modifiers={[...bareRow, listRowSeparator('hidden'), padding({ all: Spacing.l }), frame({ maxWidth: Infinity }), multilineTextAlignment('center')]}>
            <AppMark />
            <Text modifiers={[Type.display]}>{t('paywallTitle')}</Text>
            <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{t('paywallSubtitle')}</Text>
          </VStack>
        </Section>
        <Section>
          <VStack spacing={Spacing.m} modifiers={[...bareRow, listRowSeparator('hidden')]}>
            {plans.map((plan) => (
              <PlanCard key={plan.id} plan={plan} showsAbout={plans.length === 1 || plans.some(({ about }) => about !== plan.about)} isSelected={plan.id === selected.id} onPress={() => select(plan)} />
            ))}
          </VStack>
        </Section>
        <Section title={t('paywallIncluded')}>
          <FeatureRows />
        </Section>
      </List>
    </FootButton>
  );
}

/** The App Store's own subscription screen. */
function StorePaywall({ onSubscribed }: PaywallProps) {
  const { isPending, isBusy, onStart, onEnd, restore } = useStorePlans(onSubscribed);
  return (
    <FootButton
      isBar
      button={
        <VStack spacing={Spacing.s} modifiers={[padding({ bottom: Spacing.xs })]}>
          {isPending ? <Pending /> : null}
          <SmallPrint isBusy={isBusy} onRestore={restore} />
        </VStack>
      }>
      <StorePlans ids={plansOnSale} title={t('paywallTitle')} subtitle={t('paywallSubtitle')} onStart={onStart} onEnd={onEnd} />
    </FootButton>
  );
}

const isActive = ({ entitlements }: CustomerInfo) => Object.keys(entitlements.active).length > 0;

/** The one designed in RevenueCat's dashboard. */
function DesignedPaywall({ onSubscribed }: PaywallProps) {
  const { onPurchase, onRestore } = useDesignedPlans(onSubscribed);
  return (
    <RNHostView>
      <RevenueCatUI.Paywall
        style={{ flex: 1 }}
        options={{ displayCloseButton: false }}
        onPurchaseCompleted={({ customerInfo }) => onPurchase(isActive(customerInfo))}
        onRestoreCompleted={({ customerInfo }) => onRestore(isActive(customerInfo))}
      />
    </RNHostView>
  );
}

const Pending = () => <IconLine title={t('paywallPending')} systemImage={Symbol.info} modifiers={[Type.rowDetail]} />;

/** Restoring, and what a page that sells has to link. */
function SmallPrint({ isBusy, onRestore }: { isBusy: boolean; onRestore: () => void }) {
  const { push } = useNavigation();
  const openLegal = () => push({ screen: 'settings', page: 'legal' });
  return (
    <HStack spacing={Spacing.l} modifiers={[Type.label]}>
      <Button label={t('paywallRestore')} onPress={onRestore} modifiers={[buttonStyle('borderless'), disabled(isBusy)]} />
      <Button label={t('legalTermsOfService')} onPress={openLegal} modifiers={[buttonStyle('borderless')]} />
      <Button label={t('legalPrivacyPolicy')} onPress={openLegal} modifiers={[buttonStyle('borderless')]} />
    </HStack>
  );
}

const card = shapes.roundedRectangle({ cornerRadius: Radius.xl });
const outline = strokeBorder({ content: Colors.accent, style: { lineWidth: Spacing.xxs }, shape: 'roundedRectangle', cornerRadius: Radius.xl });

function PlanCard({ plan, showsAbout, isSelected, onPress }: { plan: Plan; /** Left out when every plan says the same: it would tell them apart by nothing. */ showsAbout: boolean; isSelected: boolean; onPress: () => void }) {
  return (
    <Button onPress={picked(onPress)} modifiers={[buttonStyle('plain'), accessibilityElement('combine'), ...(isSelected ? [accessibilityAddTraits(['isSelected'])] : [])]}>
      <VStack alignment="leading" spacing={Spacing.s} modifiers={[padding({ all: Spacing.l }), background(Colors.surface, card), ...(isSelected ? [outline] : [])]}>
        <HStack spacing={Spacing.s}>
          <VStack alignment="leading" spacing={Spacing.xs}>
            <Text modifiers={[Type.sectionTitle]}>{plan.title}</Text>
            <Text modifiers={[Type.rowDetail]}>{priceOf(plan)}</Text>
          </VStack>
          <Spacer />
          <Image
            systemName={isSelected ? Symbol.success : Symbol.notDone}
            modifiers={[font({ size: IconSize.small }), foregroundStyle(isSelected ? Colors.accent : Ink.tertiary), accessibilityHidden(true)]}
          />
        </HStack>
        {showsAbout && plan.about ? (
          <>
            <Divider />
            <Text modifiers={[Type.rowTitle, foregroundStyle(Ink.secondary), multilineTextAlignment('leading')]}>{plan.about}</Text>
          </>
        ) : null}
      </VStack>
    </Button>
  );
}

function AccountMenu() {
  const { present } = useNavigation();
  const signOut = useSignOut();
  return (
    <Menu label={t('paywallAccount')} systemImage={Symbol.profile} modifiers={[labelStyle('iconOnly')]}>
      <Button label={t('paywallAccount')} systemImage={Symbol.profile} onPress={() => present({ sheet: 'editProfile' })} />
      <Button label={t('signOutButton')} systemImage={Symbol.signOut} onPress={signOut} />
    </Menu>
  );
}
