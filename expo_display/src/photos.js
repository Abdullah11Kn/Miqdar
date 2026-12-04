// The food photos, bundled into the page by esbuild. Sources and licences: photos/CREDITS.md.
import saleeg from '../photos/saleeg.jpg';
import kabsa from '../photos/kabsa.jpg';
import kabsaRaisins from '../photos/kabsa_raisins.jpg';
import hummus from '../photos/hummus.jpg';
import harees from '../photos/harees.jpg';
import mandi from '../photos/mandi.jpg';
import fattoush from '../photos/fattoush.jpg';
import salad from '../photos/salad.jpg';

export const PHOTOS = { saleeg, kabsa, kabsaRaisins, hummus, harees, mandi, fattoush, salad };

// The ring of Gulf dishes, in the order they come round.
export const RING = [
  { photo: 'kabsa', ar: 'كبسة', en: 'Kabsa' },
  { photo: 'hummus', ar: 'حمّص', en: 'Hummus' },
  { photo: 'harees', ar: 'هريس', en: 'Harees' },
  { photo: 'mandi', ar: 'مندي', en: 'Mandi' },
  { photo: 'fattoush', ar: 'فتوش', en: 'Fattoush' },
  { photo: 'saleeg', ar: 'سليق', en: 'Saleeg' },
  { photo: 'kabsaRaisins', ar: 'كبسة', en: 'Kabsa' },
  { photo: 'salad', ar: 'سلطة عربية', en: 'Arab salad' },
];
