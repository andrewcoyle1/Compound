import { QuestionsBefore } from '@/design/question';
import { questionsBefore } from '@/features/onboarding/onboarding';
import { SubscribeScreen } from '@/features/paywall/SubscribeScreen';
import { Tab } from '@/screens';

export { ScreenError as ErrorBoundary } from '@/ScreenError';

export default function Subscribe() {
  return (
    <QuestionsBefore value={questionsBefore('account')}>
      <Tab>
        <SubscribeScreen />
      </Tab>
    </QuestionsBefore>
  );
}
