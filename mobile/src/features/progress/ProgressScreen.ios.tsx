import { Button, HStack, List, Menu, Section, Spacer, Text, Toolbar, ToolbarItem } from '@expo/ui/swift-ui';
import { foregroundStyle, labelStyle, listSectionMargins, listSectionSpacing, navigationTitle, scrollIndicators } from '@expo/ui/swift-ui/modifiers';

import { weekStartOf } from '@maths';

import { LoadFailure } from '@/data/LoadFailure';
import { addDays, dayKeyOf, firstWeekday } from '@/day';
import { ListRowButton, LoadingView } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Type } from '@/design/tokens';
import { ProfileButton } from '@/features/social/ProfileButton';
import { t } from '@/l10n';
import { useNavigation } from '@/navigation';
import { MethodInfoButton } from '@/science/MethodInfoButton';
import type { MethodId } from '@/science/methods';

import { siteGroups, siteName } from './body';
import { MetricCards } from './MetricCard';
import { ProgressCarousel } from './ProgressCarousel';
import { highlights, isHidden, sections } from './sections';
import { useProgress } from './useProgress';

/** The Progress tab: the week at a glance, then a section of cards for each thing the app follows. */
export function ProgressScreen() {
  const { present } = useNavigation();
  return (
    <Toolbar modifiers={[navigationTitle(t('tabProgress'))]}>
      <Overview />
      <Toolbar.Content>
        <ProfileButton />
        <ToolbarItem placement="topBarTrailing">
          <Menu label={t('progressLogBodyMetrics')} systemImage={Symbol.add} modifiers={[labelStyle('iconOnly')]}>
            <Button label={t('logWeightTitle')} systemImage={Symbol.scaleWeight} onPress={() => present({ sheet: 'logWeight' })} />
            <Menu label={t('progressLogMeasurement')} systemImage={Symbol.measurement}>
              {siteGroups.map(({ title, sites }) => (
                <Section key={title} title={t(title)}>
                  {sites.map((site) => (
                    <Button key={site} label={t(siteName[site])} onPress={() => present({ sheet: 'logMeasurement', site })} />
                  ))}
                </Section>
              ))}
            </Menu>
          </Menu>
        </ToolbarItem>
      </Toolbar.Content>
    </Toolbar>
  );
}

function Overview() {
  const { push } = useNavigation();
  const { hasFailed, progress, settings } = useProgress();
  if (hasFailed) return <LoadFailure title={t('progressLoadFailure')} />;
  if (!progress) return <LoadingView />;
  const shown = sections.filter(({ id }) => !isHidden(id, settings));
  const lastWeek = addDays(weekStartOf(dayKeyOf(progress.now), firstWeekday()), -7);
  return (
    <List modifiers={[scrollIndicators('hidden'), listSectionSpacing('compact')]}>
      <Section modifiers={[listSectionMargins({ edges: 'horizontal', length: 0 })]}>
        <ProgressCarousel progress={progress} />
      </Section>
      {shown.map(({ id, title, method }) => (
        <Section key={id} header={<CardsHeader title={t(title)} method={method} onSeeAll={() => push({ screen: 'progressSection', section: id })} />}>
          <MetricCards metrics={highlights(id, progress)} progress={progress} empty={t('progressNoWorkouts')} />
        </Section>
      ))}
      <Section header={<CardsHeader title={t('progressGeneralHeader')} />}>
        <MetricCards metrics={[{ of: 'steps' }]} progress={progress} empty="" />
      </Section>
      <Section header={<CardsHeader title={t('progressMore')} />}>
        {/* A hidden section is still a tap away. */}
        {sections
          .filter(({ id }) => isHidden(id, settings))
          .map(({ id, title, symbol }) => (
            <ListRowButton key={id} title={t(title)} systemImage={symbol} onPress={() => push({ screen: 'progressSection', section: id })} />
          ))}
        <ListRowButton title={t('weeklyReviewTitle')} systemImage={Symbol.weeklyReview} onPress={() => push({ screen: 'weeklyReview', week: lastWeek })} />
        <ListRowButton title={t('progressCustomizeAnalytics')} systemImage={Symbol.filter} onPress={() => push({ screen: 'settings', page: 'analytics' })} />
      </Section>
    </List>
  );
}

/** A section's title, how its figures are worked out, and the way to the rest of it. */
export function CardsHeader({ title, method, onSeeAll }: { title: string; method?: MethodId; onSeeAll?: () => void }) {
  return (
    <HStack>
      <Text modifiers={[Type.sectionTitle, foregroundStyle(Colors.accent)]}>{title}</Text>
      {method ? <MethodInfoButton method={method} /> : null}
      <Spacer />
      {onSeeAll ? <Button label={t('seeAll')} onPress={onSeeAll} modifiers={[Type.rowDetail]} /> : null}
    </HStack>
  );
}
