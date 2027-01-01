import { Button, ContentUnavailableView, Divider, HStack, List, ScrollView, Section, Spacer, SwipeActions, Text, TextField, type TextFieldRef, VStack, useNativeState } from '@expo/ui/swift-ui';
import {
  accessibilityLabel, accessibilityValue, background, buttonBorderShape, buttonStyle, contentShape, disabled, foregroundStyle, frame, labelStyle, lineLimit, monospacedDigit,
  navigationBarTitleDisplayMode, navigationTitle, padding, scrollDismissesKeyboard, scrollIndicators, shapes, tint,
} from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { useEffect, useMemo, useRef, useState } from 'react';

import { confirmed } from '@/confirm';
import { LoadFailure } from '@/data/LoadFailure';
import { useUserData, useWhileShown, valueOf } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { sources } from '@/data/sources';
import { Glyph, LoadingView, QuietButton } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Radius, Spacing, Type } from '@/design/tokens';
import { FootButton } from '@/design/views';
import { timeAgo } from '@/format';
import { formatNumber, t } from '@/l10n';
import type { SessionComment } from '@/models/social';
import { useNavigation } from '@/navigation';
import { useNow } from '@/useNow';

import { Avatar } from './Avatar';
import { useOpenPerson } from './People';
import { fullName, profilePicture } from './profile';
import { type Mentionable, insertMention, mentionSuggestions, mentionables, mentionedIds, textParts, threaded, visibleComments } from './thread';
import { useFollowing, useSocialSave } from './usePeople';
import { addComment, deleteComment, likeComment } from './writes';

/** A workout's comments, and the field to add one. */
export function CommentsScreen({ sessionId, authorId }: { sessionId: string; authorId: string }) {
  const { profile } = useUserData();
  const save = useSocialSave();
  const { following } = useFollowing();
  const live = useWhileShown(sources.comments(sessionId, authorId));
  // Known by name before they have commented.
  const author = valueOf(useWhileShown(sources.publicProfile(authorId)));
  const all = valueOf(live);
  const comments = useMemo(() => visibleComments(all ?? [], profile), [all, profile]);
  const known = useMemo(() => mentionables([profile, ...following, ...(author ? [author] : [])], comments), [profile, following, author, comments]);
  const [replyingTo, setReplyingTo] = useState<SessionComment>();
  const field = useRef<TextFieldRef>(null);

  // An empty thread has nothing to read, so the only thing to do is write.
  const isEmpty = all !== undefined && comments.length === 0;
  const hasOpened = useRef(false);
  useEffect(() => {
    if (all === undefined || hasOpened.current) return;
    hasOpened.current = true;
    if (isEmpty) void field.current?.focus();
  }, [all, isEmpty]);

  const post = async (text: string, picked: readonly Mentionable[]) => {
    const comment: SessionComment = {
      id: newId(), sessionId, sessionAuthorId: authorId, authorId: profile.userId, authorName: fullName(profile) ?? null, authorImageUrl: profilePicture(profile) ?? null, text, dateCreated: new Date(),
      parentId: replyingTo?.id ?? null, mentionedUserIds: mentionedIds(text, picked), likedByUserIds: [],
    };
    if (!(await save(addComment(comment, replyingTo?.authorId), t('commentsPostFailed'), 'CommentsView_AddComment'))) return false;
    void Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light);
    setReplyingTo(undefined);
    return true;
  };
  const reply = (comment: SessionComment) => {
    // Replies stay one level deep: one to a reply joins its thread.
    setReplyingTo(comments.find(({ id }) => id === comment.parentId) ?? comment);
    void field.current?.focus();
  };

  return (
    <FootButton button={<Composer field={field} known={known} replyingTo={replyingTo} onCancelReply={() => setReplyingTo(undefined)} onSend={post} />}>
      <List modifiers={[navigationTitle(t('socialComments')), navigationBarTitleDisplayMode('inline'), scrollIndicators('hidden'), scrollDismissesKeyboard('interactively')]}>
        {live.status === 'failed' ? (
          <LoadFailure title={t('commentsLoadFailedTitle')} onRetry={live.retry} />
        ) : live.status === 'loading' ? (
          <LoadingView />
        ) : isEmpty ? (
          <ContentUnavailableView title={t('commentsEmptyTitle')} systemImage={Symbol.comments} description={t('commentsEmptyMessage')} />
        ) : (
          <Section>
            {threaded(comments).map(({ comment, isReply }) => (
              <CommentRow key={comment.id} comment={comment} isReply={isReply} known={known} onReply={() => reply(comment)} />
            ))}
          </Section>
        )}
      </List>
    </FootButton>
  );
}

function CommentRow({ comment, isReply, known, onReply }: { comment: SessionComment; isReply: boolean; known: readonly Mentionable[]; onReply: () => void }) {
  const { uid, profile } = useUserData();
  const { present } = useNavigation();
  const open = useOpenPerson();
  const save = useSocialSave();
  const now = useNow();
  const { id, authorId } = comment;
  const name = comment.authorName ?? t('socialUnknown');
  const likes = comment.likedByUserIds.length;
  const isLiked = comment.likedByUserIds.includes(uid);

  const remove = async () => {
    if (!(await confirmed(t('commentsDeleteTitle'), t('commentsDeleteMessage'), t('commentsDelete')))) return;
    void save([deleteComment(id, new Date())], t('commentsDeleteFailed'), 'CommentsView_DeleteComment');
  };
  const like = () => {
    if (!isLiked) void Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light);
    void save([likeComment(profile, id, !isLiked)], t('likeFailed'), isLiked ? 'CommentsView_UnlikeComment' : 'CommentsView_LikeComment');
  };
  const report = () => present({ sheet: 'report', type: 'comment', id, authorId });
  const under = [Type.labelStrong, foregroundStyle(Ink.secondary), frame({ minHeight: ControlSize.row }), contentShape(shapes.rectangle())];
  return (
    <SwipeActions>
      <HStack alignment="top" spacing={Spacing.m} modifiers={[padding({ leading: isReply ? ControlSize.thumbnail : 0, top: Spacing.xs })]}>
        <Button onPress={() => open(authorId)} modifiers={[buttonStyle('plain'), accessibilityLabel(name)]}>
          <Avatar url={comment.authorImageUrl ?? undefined} name={name} size={ControlSize.thumbnail} />
        </Button>
        <VStack alignment="leading" spacing={Spacing.xxs} modifiers={[frame({ maxWidth: Infinity, alignment: 'leading' })]}>
          <HStack alignment="firstTextBaseline" spacing={Spacing.s}>
            <Text modifiers={[Type.rowDetailStrong]}>{name}</Text>
            <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{timeAgo(comment.dateCreated, now)}</Text>
          </HStack>
          <Text modifiers={[Type.rowDetail]}>
            {textParts(comment, known).map(({ text, isMention }, index) => (
              <Text key={index} modifiers={isMention ? [Type.rowDetailStrong] : []}>
                {text}
              </Text>
            ))}
          </Text>
          <HStack spacing={Spacing.l}>
            <Button onPress={onReply} modifiers={[buttonStyle('plain')]}>
              <Text modifiers={under}>{t('commentsReply')}</Text>
            </Button>
            {authorId === uid ? (
              <Button onPress={() => void remove()} modifiers={[buttonStyle('plain')]}>
                <Text modifiers={under}>{t('commentsDelete')}</Text>
              </Button>
            ) : (
              <Button onPress={report} modifiers={[buttonStyle('plain')]}>
                <Text modifiers={under}>{t('reportCommentAction')}</Text>
              </Button>
            )}
          </HStack>
        </VStack>
        <Button onPress={like} modifiers={[buttonStyle('plain'), accessibilityLabel(t(isLiked ? 'commentsUnlike' : 'commentsLike')), accessibilityValue(t('socialLikes', { count: likes }))]}>
          <VStack spacing={Spacing.xxs} modifiers={[frame({ minWidth: ControlSize.row, minHeight: ControlSize.row }), contentShape(shapes.rectangle())]}>
            <Glyph name={isLiked ? Symbol.isLiked : Symbol.like} style={isLiked ? Colors.accent : Ink.secondary} />
            {likes > 0 ? <Text modifiers={[Type.label, monospacedDigit(), foregroundStyle(Ink.secondary)]}>{formatNumber(likes)}</Text> : null}
          </VStack>
        </Button>
      </HStack>
      <SwipeActions.Actions edge="leading" allowsFullSwipe>
        <Button label={t('commentsReply')} systemImage={Symbol.reply} onPress={onReply} modifiers={[tint(Colors.accent)]} />
      </SwipeActions.Actions>
      <SwipeActions.Actions edge="trailing" allowsFullSwipe={false}>
        {authorId === uid ? (
          <Button label={t('commentsDelete')} systemImage={Symbol.delete} onPress={() => void remove()} modifiers={[tint(Colors.danger)]} />
        ) : (
          <Button label={t('reportCommentAction')} systemImage={Symbol.report} onPress={report} modifiers={[tint(Colors.warning)]} />
        )}
      </SwipeActions.Actions>
    </SwipeActions>
  );
}

type ComposerProps = {
  field: React.RefObject<TextFieldRef | null>;
  known: readonly Mentionable[];
  replyingTo?: SessionComment;
  onCancelReply: () => void;
  /** Whether it was posted; if not, what was typed stays. */
  onSend: (text: string, picked: readonly Mentionable[]) => Promise<boolean>;
};

/** The field at the foot, with whom the comment replies to and who can be mentioned over it. */
function Composer({ field, known, replyingTo, onCancelReply, onSend }: ComposerProps) {
  const { uid } = useUserData();
  const typed = useNativeState('');
  const [draft, setDraft] = useState('');
  const [picked, setPicked] = useState<Mentionable[]>([]);
  const isSending = useRef(false);
  const write = (text: string) => {
    typed.value = text;
    setDraft(text);
  };
  const mention = (person: Mentionable) => {
    write(insertMention(draft, person));
    setPicked((current) => [...current, person]);
  };
  const send = async () => {
    const text = draft.trim();
    if (!text || isSending.current) return;
    isSending.current = true;
    if (await onSend(text, picked)) {
      write('');
      setPicked([]);
    }
    isSending.current = false;
  };
  const suggestions = mentionSuggestions(draft, known, uid);
  const prompt = t(replyingTo ? 'commentsAddReply' : 'commentsAddComment');
  return (
    <VStack alignment="leading" spacing={Spacing.s} modifiers={[padding({ horizontal: Spacing.l, vertical: Spacing.s }), background(Colors.surface, shapes.roundedRectangle({ cornerRadius: Radius.xl }))]}>
      {replyingTo ? (
        <HStack spacing={Spacing.s}>
          <Text modifiers={[Type.label, foregroundStyle(Ink.secondary), lineLimit(1)]}>{t('commentsReplyingTo', { name: replyingTo.authorName ?? t('commentsCommentFallback') })}</Text>
          <Spacer />
          <Button label={t('commentsCancelReply')} systemImage={Symbol.clear} onPress={onCancelReply} modifiers={[labelStyle('iconOnly'), buttonStyle('plain'), foregroundStyle(Ink.secondary), frame({ minWidth: ControlSize.row })]} />
        </HStack>
      ) : null}
      {suggestions.length > 0 ? (
        <ScrollView axes="horizontal" showsIndicators={false}>
          <HStack spacing={Spacing.s}>
            {suggestions.map((person) => (
              <QuietButton key={person.id} label={person.name} onPress={() => mention(person)} modifiers={[buttonBorderShape('capsule'), accessibilityLabel(t('commentsMention', { name: person.name }))]} />
            ))}
          </HStack>
        </ScrollView>
      ) : null}
      {replyingTo || suggestions.length > 0 ? <Divider /> : null}
      <HStack alignment="bottom" spacing={Spacing.s}>
        <TextField ref={field} text={typed} axis="vertical" placeholder={prompt} onTextChange={setDraft} modifiers={[lineLimit({ min: 1, max: 5 }), accessibilityLabel(prompt), frame({ minHeight: ControlSize.row })]} />
        <Button
          label={t('commentsSend')}
          systemImage={Symbol.send}
          onPress={() => void send()}
          modifiers={[labelStyle('iconOnly'), buttonStyle('borderedProminent'), buttonBorderShape('circle'), disabled(!draft.trim()), frame({ minHeight: ControlSize.row })]}
        />
      </HStack>
    </VStack>
  );
}
