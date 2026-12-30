import { Animation, animation, contentTransition } from '@expo/ui/swift-ui/modifiers';
import { useReducedMotion } from 'react-native-reanimated';

/** Makes a figure's digits roll when it changes, and only then. */
export const useRoll = (figure: string) => (useReducedMotion() ? [] : [contentTransition('numericText'), animation(Animation.smooth(), Number(figure.replace(/\D/g, '')))]);
