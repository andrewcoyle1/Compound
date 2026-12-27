import { useUserData } from '@/data/LiveProvider';
import { paths } from '@/data/sources';
import { reportError } from '@/data/store';
import { type Food, food } from '@/models/nutrition';

/** Puts a food found online in the user's library, which happens once it is eaten. One of their own is there already. */
export function useKeepFood() {
  const { uid, store } = useUserData();
  return (found: Food) => {
    if (found.authorId) return;
    // What was eaten is logged with its own figures, so it doesn't wait for this or fail with it.
    store.merge(`${paths.foods(uid)}/${found.ingredientId}`, food.encode({ ...found, authorId: uid })).catch((error: unknown) => reportError('Could not keep a food found online', error));
  };
}
