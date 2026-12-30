import type { ImageSourcePropType } from 'react-native';

/** The bundled equipment pictures, by the name the catalogue gives (`imageName`). Metro needs each `require` spelled out. */
const pictures: Record<string, ImageSourcePropType> = {
  adjustable_bench_icon: require('@assets/equipment/adjustable_bench_icon.webp'),
  axle_bar_icon: require('@assets/equipment/axle_bar_icon.webp'),
  barbell_icon: require('@assets/equipment/barbell_icon.webp'),
  bumper_plates_icon: require('@assets/equipment/bumper_plates_icon.webp'),
  dumbbells_icon: require('@assets/equipment/dumbbells_icon.webp'),
  kettlebells_icon: require('@assets/equipment/kettlebells_icon.webp'),
  medicine_ball_icon: require('@assets/equipment/medicine_ball_icon.webp'),
  swiss_bar_icon: require('@assets/equipment/swiss_bar_icon.webp'),
  trap_bar_icon: require('@assets/equipment/trap_bar_icon.webp'),
  weight_plates_icon: require('@assets/equipment/weight_plates_icon.webp'),
};

export const equipmentPicture = (name: string | undefined): ImageSourcePropType | undefined => (name ? pictures[name] : undefined);
