import {
  Button, ContentUnavailableView, HStack, Image, Label, List, ProgressView, ScrollView, Section, Spacer, Text, TextField, Toolbar, ToolbarItem, VStack, useNativeState,
} from '@expo/ui/swift-ui';
import {
  accessibilityElement, accessibilityHidden, accessibilityLabel, background, buttonBorderShape, buttonStyle, defaultScrollAnchorForRole, disabled, font, foregroundStyle,
  frame, id, italic, labelStyle, lineLimit, listRowBackground, multilineTextAlignment, navigationBarTitleDisplayMode, navigationTitle, onScrollPhaseChange, onSubmit, padding,
  scrollDismissesKeyboard, scrollPosition, scrollTargetLayout, shapes, submitLabel, textSelection,
} from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { useEffect, useRef, useState } from 'react';
import { Alert } from 'react-native';

import { track } from '@/data/analytics';
import type { CoachContext } from '@/data/coach';
import { dayKeyOf, startOfDay } from '@/day';
import { CallToActionButton, IconLine, LoadingView, QuietButton } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, IconSize, Ink, Radius, Spacing, Tinted, Type } from '@/design/tokens';
import { FootButton } from '@/design/views';
import { useSession } from '@/features/auth/SessionProvider';
import { fullDate } from '@/format';
import { t } from '@/l10n';
import { useLeaveSheet } from '@/leaveSheet';
import type { CoachMessage } from '@/models/social';
import { useNavigation } from '@/navigation';
import { tellFailure } from '@/tellFailure';

import { CoachBlockView, Suggestion } from './CoachBlocks';
import { plainText, runsOf } from './markdown';
import { useCoach } from './useCoach';
import { useConversation } from './useConversation';
import { failureText, readingText, suggestions } from './words';

type Chat = ReturnType<typeof useConversation>;

/** The AI coach: the user's permission first, then today's chat, or an earlier one to read. */
export function CoachScreen({ about, chatId }: { about: CoachContext; chatId?: string }) {
  const { push } = useNavigation();
  const { hasConsented } = useCoach();
  const { premium } = useSession();
  const chat = useConversation(about, chatId);
  const { gatePassed } = chat;
  const needsPremium = !premium.isPremium || chat.gate === 'premium';
  const wasActive = useRef(premium.isActive);
  useEffect(() => {
    if (premium.isActive && !wasActive.current) gatePassed();
    wasActive.current = premium.isActive;
  }, [premium.isActive, gatePassed]);
  const isOpen = hasConsented && !needsPremium && !chat.gate;
  const title = isOpen && chat.isReadOnly ? (chat.chat?.day ? fullDate(startOfDay(chat.chat.day)) : (chat.chat?.title ?? '')) : t('coachTitle');
  return (
    <Toolbar modifiers={[navigationTitle(title), navigationBarTitleDisplayMode('inline')]}>
      {hasConsented === undefined ? (
        <LoadingView />
      ) : needsPremium ? (
        <Premium onRetry={premium.isActive ? gatePassed : undefined} />
      ) : !isOpen ? (
        <Consent onGiven={gatePassed} />
      ) : (
        <Conversation chat={chat} about={about} />
      )}
      {isOpen && !chat.isReadOnly ? (
        <Toolbar.Content>
          <ToolbarItem placement="topBarTrailing">
            <Button label={t('coachChats')} systemImage={Symbol.history} onPress={() => push({ screen: 'coachChats', about })} modifiers={[labelStyle('iconOnly')]} />
          </ToolbarItem>
        </Toolbar.Content>
      ) : null}
    </Toolbar>
  );
}

/** `onRetry` for a subscriber the server turned away, which can be a few minutes behind the store. */
const Premium = ({ onRetry }: { onRetry?: () => void }) => {
  const { present } = useNavigation();
  return (
  <ContentUnavailableView
    title={t('coachPremiumTitle')}
    systemImage={Symbol.coach}
    description={t('coachPremiumMessage')}
    actions={
      <Button onPress={onRetry ?? (() => present({ sheet: 'paywall' }))} modifiers={[buttonStyle('borderedProminent')]}>
        <Text modifiers={[foregroundStyle(Colors.onAccent)]}>{t(onRetry ? 'tryAgainButton' : 'coachSeePlans')}</Text>
      </Button>
    }
  />
  );
};

/** What is shared and with whom, before any of it is (App Review guideline 5.1.2(i)). */
function Consent({ onGiven }: { onGiven: () => void }) {
  const leave = useLeaveSheet();
  const { pop } = useNavigation();
  const { giveConsent } = useCoach();
  const [isGiving, setIsGiving] = useState(false);
  const allow = async () => {
    setIsGiving(true);
    const isGiven = await giveConsent();
    setIsGiving(false);
    if (!isGiven) return;
    void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
    onGiven();
  };
  return (
    <FootButton
      isBar
      button={
        <VStack spacing={Spacing.s} modifiers={[padding({ bottom: Spacing.xs })]}>
          <CallToActionButton label={t('coachConsentAllow')} isDisabled={isGiving} onPress={() => void allow()} />
          <CallToActionButton
            isPrimary={false}
            label={t('coachConsentNotNow')}
            onPress={() => {
              track('CoachView_Consent_Declined');
              // Back from one pushed on a tab, and closed when in a sheet of its own.
              pop();
              leave();
            }}
          />
        </VStack>
      }>
      <List>
        <Section>
          <VStack alignment="leading" spacing={Spacing.s} modifiers={[listRowBackground(Colors.clear)]}>
            <Image systemName={Symbol.coach} modifiers={[font({ size: IconSize.large }), foregroundStyle(Colors.accent), accessibilityHidden(true)]} />
            <Text modifiers={[Type.display]}>{t('coachConsentTitle')}</Text>
            <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{t('coachConsentBody')}</Text>
          </VStack>
        </Section>
        <Section title={t('coachConsentReadsHeader')}>
          <Label title={t('coachConsentReadsWorkouts')} systemImage={Symbol.workout} />
          <Label title={t('coachConsentReadsMeals')} systemImage={Symbol.meal} />
          <Label title={t('coachConsentReadsBody')} systemImage={Symbol.scaleWeight} />
          <Label title={t('coachConsentReadsStepsApple')} systemImage={Symbol.steps} />
        </Section>
        <Section title={t('coachConsentNeverHeader')} footer={<Text>{t('coachConsentFooter')}</Text>}>
          <Label title={t('coachConsentNeverPhotos')} systemImage={Symbol.camera} />
          <Label title={t('coachConsentNeverPeople')} systemImage={Symbol.friends} />
          <Label title={t('coachConsentNeverStrava')} systemImage={Symbol.cardio} />
        </Section>
      </List>
    </FootButton>
  );
}

/** The end of the chat, to scroll to. */
const latest = 'latest';

function Conversation({ chat, about }: { chat: Chat; about: CoachContext }) {
  const { messages, answering, isReadOnly, askAgain, unanswered, failedRetakes, status } = chat;
  const position = useNativeState<string | null>(null);
  const [isBehind, setIsBehind] = useState(false);
  const toLatest = () => {
    position.value = latest;
    setIsBehind(false);
  };
  const ask = (question: string) => {
    if (!chat.ask(question)) return false;
    void Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light);
    toLatest();
    return true;
  };

  /** Only which it was, never the answer. */
  const rate = (isHelpful: boolean) => {
    void Haptics.selectionAsync();
    track('CoachView_Feedback', { context: about.kind, rating: isHelpful ? 'up' : 'down' });
    Alert.alert(t('coachFeedbackThanks'));
  };

  const failures = Object.keys(unanswered).filter((id) => unanswered[id] !== 'stopped').length + failedRetakes;
  const seenFailures = useRef(failures);
  useEffect(() => {
    if (failures > seenFailures.current) void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Error);
    seenFailures.current = failures;
  }, [failures]);
  useEffect(() => {
    if (failedRetakes > 0) tellFailure(t('coachRegenerateFailed'));
  }, [failedRetakes]);

  if (status === 'loading') return <LoadingView />;
  const isEmpty = messages.length === 0;
  const offers = !isReadOnly && !answering && (isEmpty || (about.kind !== 'today' && !chat.hasAsked));
  return (
    <FootButton
      button={
        <VStack spacing={Spacing.s}>
          {isBehind ? (
            <Button
              label={t('coachJumpToLatest')}
              systemImage={Symbol.jumpToLatest}
              onPress={toLatest}
              modifiers={[labelStyle('iconOnly'), buttonStyle('glass'), buttonBorderShape('circle')]}
            />
          ) : null}
          {isReadOnly ? <DayEnded about={about} /> : <Composer chat={chat} onAsk={ask} />}
        </VStack>
      }>
      <ScrollView
        modifiers={[
          background(Colors.canvas),
          scrollDismissesKeyboard('interactively'),
          // Opens on the newest and stays there as the answer grows, but a short chat starts at the top.
          defaultScrollAnchorForRole('bottom', 'initialOffset'),
          defaultScrollAnchorForRole('bottom', 'sizeChanges'),
          defaultScrollAnchorForRole('top', 'alignment'),
          scrollPosition(position, { anchor: 'bottom' }),
          onScrollPhaseChange((phase, { contentOffsetY, containerHeight, contentHeight }) => {
            if (phase === 'idle') setIsBehind(contentHeight - contentOffsetY - containerHeight > ControlSize.hero);
          }),
        ]}>
        <VStack alignment="leading" spacing={Spacing.m} modifiers={[padding({ all: Spacing.l }), scrollTargetLayout()]}>
          {isEmpty && !isReadOnly ? <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{t('coachIntroduction')}</Text> : null}
          {messages.map((message, index) => (
            <VStack key={message.id} alignment="leading" spacing={Spacing.s} modifiers={[id(message.id)]}>
              <Message message={message} isPast={isReadOnly} onAsk={isReadOnly ? undefined : ask} />
              {index === messages.length - 1 && askAgain ? (
                <HStack spacing={Spacing.l} modifiers={[Type.rowDetail]}>
                  <Button label={t('coachRegenerate')} systemImage={Symbol.regenerate} onPress={askAgain} modifiers={[buttonStyle('borderless')]} />
                  <Button label={t('coachHelpful')} systemImage={Symbol.helpful} onPress={() => rate(true)} modifiers={[buttonStyle('borderless'), labelStyle('iconOnly')]} />
                  <Button label={t('coachNotHelpful')} systemImage={Symbol.notHelpful} onPress={() => rate(false)} modifiers={[buttonStyle('borderless'), labelStyle('iconOnly')]} />
                </HStack>
              ) : null}
              <Unanswered chat={chat} question={message} />
            </VStack>
          ))}
          {answering ? <Answer answering={answering} /> : null}
          {offers ? <Offers about={about} onAsk={ask} /> : null}
          <Text modifiers={[Type.label, foregroundStyle(Ink.tertiary), multilineTextAlignment('center'), frame({ maxWidth: Infinity }), id(latest)]}>{t('coachDisclaimer')}</Text>
        </VStack>
      </ScrollView>
    </FootButton>
  );
}

const Offers = ({ about: { kind, title }, onAsk }: { about: CoachContext; onAsk: (question: string) => void }) => (
  <VStack alignment="leading" spacing={Spacing.s}>
    {title ? <Text modifiers={[Type.sectionTitle]}>{title}</Text> : null}
    {suggestions[kind].map((key) => (
      <Suggestion key={key} question={t(key)} onPress={() => onAsk(t(key))} />
    ))}
  </VStack>
);

function Bubble({ text, isUser, isStreaming }: { text: string; isUser: boolean; isStreaming?: boolean }) {
  const plain = plainText(text);
  return (
    <HStack modifiers={[accessibilityElement('ignore'), accessibilityLabel(t(isUser ? 'coachYouSaid' : 'coachCoachSaid', { text: plain }))]}>
      {isUser ? <Spacer minLength={Spacing.xxl} /> : null}
      {/* Held down, the system offers to copy it. */}
      <Text
        modifiers={[
          Type.rowTitle, textSelection(true), padding({ all: Spacing.m }),
          background(isUser ? Tinted.accent : Colors.surface, shapes.roundedRectangle({ cornerRadius: Radius.l })),
        ]}>
        {isUser
          ? text
          : runsOf(text, isStreaming).map(({ text, isStrong, isEmphasized }, index) => (
              <Text key={index} modifiers={isStrong ? [Type.rowTitleStrong] : isEmphasized ? [italic()] : []}>
                {text}
              </Text>
            ))}
      </Text>
      {isUser ? null : <Spacer minLength={Spacing.xxl} />}
    </HStack>
  );
}

const Message = ({ message: { role, text, blocks = [] }, isPast, onAsk }: { message: CoachMessage; isPast: boolean; onAsk?: (question: string) => void }) => (
  <VStack alignment="leading" spacing={Spacing.m}>
    <Bubble text={text} isUser={role === 'user'} />
    {blocks.map((block) => (
      <CoachBlockView key={block.surfaceId} block={block} isPast={isPast} onAsk={onAsk} />
    ))}
  </VStack>
);

/** Why a question has no answer, with another go at it. One more on a spent day would only fail again. */
function Unanswered({ chat: { unanswered, answering, retry }, question }: { chat: Chat; question: CoachMessage }) {
  const why = unanswered[question.id];
  if (!why) return null;
  return (
    <HStack spacing={Spacing.s} modifiers={[frame({ maxWidth: Infinity, alignment: 'trailing' })]}>
      <IconLine title={t(failureText[why])} systemImage={Symbol.warning} iconInk={why === 'stopped' ? undefined : Colors.warning} modifiers={[Type.rowDetail, foregroundStyle(why === 'stopped' ? Ink.secondary : Ink.primary)]} />
      {why === 'dailyLimit' ? null : <QuietButton label={t('coachRetry')} onPress={() => retry(question)} modifiers={[disabled(answering !== undefined)]} />}
    </HStack>
  );
}

function Answer({ answering: { text, blocks, tool } }: { answering: NonNullable<Chat['answering']> }) {
  return (
    <VStack alignment="leading" spacing={Spacing.m}>
      {text ? <Bubble text={text} isUser={false} isStreaming /> : null}
      {blocks.map((block) => (
        <CoachBlockView key={block.surfaceId} block={block} isPast={false} />
      ))}
      {tool || !text ? (
        <HStack spacing={Spacing.s} modifiers={[accessibilityElement('combine')]}>
          <ProgressView />
          <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{readingText(tool)}</Text>
        </HStack>
      ) : null}
    </VStack>
  );
}

function DayEnded({ about }: { about: CoachContext }) {
  const { push } = useNavigation();
  return (
    <VStack spacing={Spacing.s} modifiers={[padding({ bottom: Spacing.xs })]}>
      <Text modifiers={[Type.label, foregroundStyle(Ink.secondary), multilineTextAlignment('center')]}>{t('coachDayEnded')}</Text>
      <CallToActionButton isPrimary={false} label={t('coachAskInToday')} onPress={() => push({ screen: 'coachChat', about, chatId: dayKeyOf(new Date()) })} />
    </VStack>
  );
}

/** The field at the foot. While the coach answers, Send is Stop. */
function Composer({ chat: { answering, returned, hasNewDay, messagesLeft, stop }, onAsk }: { chat: Chat; onAsk: (question: string) => boolean }) {
  const typed = useNativeState(returned?.text ?? '');
  const [draft, setDraft] = useState(returned?.text ?? '');
  const write = (text: string) => {
    typed.value = text;
    setDraft(text);
  };
  const seen = useRef(returned);
  useEffect(() => {
    if (returned && returned !== seen.current) write(returned.text);
    seen.current = returned;
  }, [returned]);
  const send = () => {
    if (onAsk(draft)) write('');
  };
  return (
    <VStack
      alignment="leading"
      spacing={Spacing.xs}
      modifiers={[padding({ horizontal: Spacing.l, vertical: Spacing.s }), background(Colors.surface, shapes.roundedRectangle({ cornerRadius: Radius.xl }))]}>
      {hasNewDay ? <IconLine title={t('coachNewDay')} systemImage={Symbol.info} modifiers={[Type.label, foregroundStyle(Ink.secondary)]} /> : null}
      {messagesLeft === undefined ? null : <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t('coachMessagesLeft', { count: messagesLeft })}</Text>}
      <HStack alignment="bottom" spacing={Spacing.s}>
        <TextField
          text={typed}
          axis="vertical"
          placeholder={t('coachInputHint')}
          onTextChange={setDraft}
          modifiers={[lineLimit({ min: 1, max: 5 }), submitLabel('send'), onSubmit(send), accessibilityLabel(t('coachInputHint')), frame({ minHeight: ControlSize.row })]}
        />
        {answering ? (
          <QuietButton
            label={t('coachStop')}
            systemImage={Symbol.stop}
            onPress={stop}
            modifiers={[labelStyle('iconOnly'), buttonBorderShape('circle'), frame({ minHeight: ControlSize.row })]}
          />
        ) : (
          <Button
            label={t('coachSend')}
            systemImage={Symbol.send}
            onPress={send}
            modifiers={[labelStyle('iconOnly'), buttonStyle('borderedProminent'), buttonBorderShape('circle'), disabled(!draft.trim()), frame({ minHeight: ControlSize.row })]}
          />
        )}
      </HStack>
    </VStack>
  );
}
