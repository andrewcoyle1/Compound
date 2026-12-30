import { SocialScreen } from '@/features/social/SocialScreen';
import { Tab } from '@/screens';

export { ScreenError as ErrorBoundary } from '@/ScreenError';

export default function Social() {
  return (
    <Tab name="social">
      <SocialScreen />
    </Tab>
  );
}
