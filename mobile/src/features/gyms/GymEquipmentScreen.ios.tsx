import { isStackList, type StackList, type WeightList } from './gym';
import { StacksScreen } from './StacksScreen';
import { useGymEditor } from './useGyms';
import { WeightsScreen } from './WeightsScreen';

/** What there is of one piece of a gym's equipment. */
export function GymEquipmentScreen({ gymId, list, itemId }: { gymId: string; list: WeightList | StackList; itemId: string }) {
  const { gym, change } = useGymEditor(gymId);
  if (!gym) return null;
  return isStackList(list) ? (
    <StacksScreen gym={gym} list={list as StackList} id={itemId} change={change} />
  ) : (
    <WeightsScreen gym={gym} list={list as WeightList} id={itemId} change={change} />
  );
}
