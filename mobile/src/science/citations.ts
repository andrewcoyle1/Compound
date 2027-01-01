/** A published source a calculation rests on. The reference reads the same in every language. */
export type Citation = {
  /** Authors to pages. */
  reference: string;
  doi?: string;
  /** For a source without a DOI. */
  url?: string;
  /** True for a book, a website or anything else unreviewed. */
  unreviewed?: true;
};

/** `doi:…`, or the web address. */
export const citationLinkText = ({ doi, url }: Citation) => (doi === undefined ? url : `doi:${doi}`);

/** Where the source opens. */
export const citationUrl = ({ doi, url }: Citation) => (doi === undefined ? url : `https://doi.org/${doi}`);

/**
 * Every source the app cites, named after its first author and year. The R numbers are those of
 * `docs/research/algorithms-evidence.md`.
 */
export const citations = {
  /** R30. */
  schneditz2023: {
    reference: 'Schneditz D, et al. (2023). Day-to-day variability in euvolemic body mass. Ren Fail 45(2):2273421.',
    doi: '10.1080/0886022X.2023.2273421',
  },
  /** R68. */
  nice2025: {
    reference: 'National Institute for Health and Care Excellence (2025). Overweight and obesity management (NICE guideline NG246).',
    url: 'https://www.nice.org.uk/guidance/NG246',
  },
  /** R113. */
  who2011: {
    reference: 'World Health Organization (2011). Waist circumference and waist–hip ratio: report of a WHO expert consultation, Geneva, 8–11 December 2008. ISBN 9789241501491.',
    url: 'https://iris.who.int/handle/10665/44583',
  },
  /** R93. */
  ebben2011: {
    reference: 'Ebben WP, Wurm B, VanderZanden TL, et al. (2011). Kinetic analysis of several variations of push-ups. J Strength Cond Res 25(10):2891–2894.',
    doi: '10.1519/JSC.0b013e31820c8587',
  },
  /** R94. */
  suprak2011: {
    reference: 'Suprak DN, Dawes J, Stephenson MD (2011). The effect of position on the percentage of body mass supported during traditional and modified push-up variants. J Strength Cond Res 25(2):497–503.',
    doi: '10.1519/JSC.0b013e3181bde2cf',
  },
  /** R84. */
  bell2023: {
    reference: 'Bell L, Strafford BW, Coleman M, Androulakis Korakakis P, Nolan D (2023). Integrating deloading into strength and physique sports training programmes: an international Delphi consensus approach. Sports Med Open 9:87.',
    doi: '10.1186/s40798-023-00633-0',
  },
  /** R85. */
  rogerson2024: {
    reference: 'Rogerson D, Nolan D, Androulakis Korakakis P, Immonen V, Wolf M, Bell L (2024). Deloading practices in strength and physique sports: a cross-sectional survey. Sports Med Open 10.',
    doi: '10.1186/s40798-024-00691-y',
  },
  /** R86. */
  bell2022: {
    reference: 'Bell L, Nolan D, Androulakis Korakakis P, et al. (2022). "You can\'t shoot another bullet until you\'ve reloaded the gun": coaches\' perceptions, practices and experiences of deloading in strength and physique sports. Front Sports Act Living 4:1073223.',
    doi: '10.3389/fspor.2022.1073223',
  },
  /** R87. */
  coleman2024: {
    reference: 'Coleman M, et al. (2024). Gaining more from doing less? The effects of a one-week deload period during supervised resistance training on muscular adaptations. PeerJ 12:e16777.',
    doi: '10.7717/peerj.16777',
  },
  /** R95. */
  pelland2026: {
    reference: 'Pelland JC, Remmert JF, Robinson ZP, Hinson SR, Zourdos MC (2026; online Dec 2025). The resistance training dose response: meta-regressions exploring the effects of weekly volume and frequency on muscle hypertrophy and strength gains. Sports Med 56(2):481–505.',
    doi: '10.1007/s40279-025-02344-w',
  },
  /** R31. */
  orsama2014: {
    reference: 'Orsama AL, Mattila E, Ermes M, van Gils M, Wansink B, Korhonen I (2014). Weight rhythms: weight increases during weekends and decreases during weekdays. Obes Facts 7(1):36–47.',
    doi: '10.1159/000356147',
  },
  /** R32. */
  turicchi2020: {
    reference: "Turicchi J, O'Driscoll R, Horgan G, Duarte C, Palmeira AL, Larsen SC, Heitmann BL, Stubbs J (2020). Weekly, seasonal and holiday body weight fluctuation patterns among individuals engaged in a European multi-centre behavioural weight loss maintenance intervention. PLoS One 15(4):e0232152.",
    doi: '10.1371/journal.pone.0232152',
  },
  /** R39. */
  walker: {
    reference: "Walker J. The Hacker's Diet (online edition, Fourmilab). Unreviewed.",
    url: 'https://fourmilab.ch/hackdiet/www/subsubsection1_4_1_0_8_3.html',
    unreviewed: true,
  },
  /** R41. */
  rauch1965: {
    reference: 'Rauch HE, Tung F, Striebel CT (1965). Maximum likelihood estimates of linear dynamic systems. AIAA J 3(8):1445–1450.',
    doi: '10.2514/3.3166',
  },
  /** R72. */
  cfr21: {
    reference: 'US Code of Federal Regulations, Title 21, §101.9(g)(4)–(5) (nutrition labelling compliance).',
    url: 'https://www.ecfr.gov/current/title-21/chapter-I/subchapter-B/part-101/subpart-A/section-101.9',
  },
  /** R102. */
  currier2026: {
    reference: 'Currier BS, et al. (2026). American College of Sports Medicine position stand. Resistance training prescription for muscle function, hypertrophy, and physical performance in healthy adults: an overview of reviews. Med Sci Sports Exerc 58(4):851–872.',
    doi: '10.1249/MSS.0000000000003897',
  },
  /** R107. */
  bull2020: {
    reference: 'Bull FC, et al. (2020). World Health Organization 2020 guidelines on physical activity and sedentary behaviour. Br J Sports Med 54(24):1451–1462.',
    doi: '10.1136/bjsports-2020-102955',
  },
  /** R108. */
  lally2010: {
    reference: 'Lally P, van Jaarsveld CHM, Potts HWW, Wardle J (2010). How are habits formed: modelling habit formation in the real world. Eur J Soc Psychol 40(6):998–1009.',
    doi: '10.1002/ejsp.674',
  },
  /** R111. */
  paluch2022: {
    reference: 'Paluch AE, et al. (2022). Daily steps and all-cause mortality: a meta-analysis of 15 international cohorts. Lancet Public Health 7(3):e219–e228.',
    doi: '10.1016/S2468-2667(21)00302-9',
  },
  /** R112. */
  ding2025: {
    reference: 'Ding D, et al. (2025). Daily steps and health outcomes in adults: a systematic review and dose-response meta-analysis. Lancet Public Health 10(8):e668–e681.',
    doi: '10.1016/S2468-2667(25)00164-1',
  },
  /** R73. */
  reynolds2006: {
    reference: 'Reynolds JM, Gordon TJ, Robergs RA (2006). Prediction of one repetition maximum strength from multiple repetition maximum testing and anthropometry. J Strength Cond Res 20(3):584–592.',
    doi: '10.1519/00124278-200608000-00020',
  },
  /** R74. */
  ribeiro2024: {
    reference: 'Ribeiro AS, et al. (2024). Accuracy of 1RM prediction equations before and after resistance training in three different lifts. Int J Strength Cond. DOI not found — locate manually.',
    url: 'https://doaj.org/article/248a0c4089a641d5b87f1ca3f9770895',
  },
  /** R75. */
  richens2014: {
    reference: 'Richens B, Cleather DJ (2014). The relationship between the number of repetitions performed at given intensities is different in endurance and strength trained athletes. Biol Sport 31(2):157–161.',
    doi: '10.5604/20831862.1099047',
  },
  /** R76. */
  halperin2022: {
    reference: 'Halperin I, et al. (2022). Accuracy in predicting repetitions to task failure in resistance exercise: a scoping review and exploratory meta-analysis. Sports Med 52(2):377–390.',
    doi: '10.1007/s40279-021-01559-x',
  },
  /** R77. */
  zourdos2016: {
    reference: 'Zourdos MC, et al. (2016). Novel resistance training-specific rating of perceived exertion scale measuring repetitions in reserve. J Strength Cond Res 30(1):267–275.',
    doi: '10.1519/JSC.0000000000001049',
  },
  /** R78. */
  epley1985: {
    reference: 'Epley B (1985). Poundage Chart. Boyd Epley Workout. Lincoln, NE: Body Enterprises. No DOI; Unreviewed (practitioner chart, cited via Reynolds 2006).',
    unreviewed: true,
  },
  /** R81. */
  robinson2024: {
    reference: 'Robinson ZP, Pelland JC, Remmert JF, Refalo MC, Jukic I, Steele J, Zourdos MC (2024). Exploring the dose–response relationship between estimated resistance training proximity to failure, strength gain, and muscle hypertrophy: a series of meta-regressions. Sports Med 54(9):2209–2231.',
    doi: '10.1007/s40279-024-02069-2',
  },
  /** R82. */
  refalo2023: {
    reference: 'Refalo MC, et al. (2023). Influence of resistance training proximity-to-failure on skeletal muscle hypertrophy: a systematic review with meta-analysis. Sports Med 53(3):649–665.',
    doi: '10.1007/s40279-022-01784-y',
  },
  /** R96. */
  pelland: {
    reference: 'Pelland JC, et al. SportRxiv preprints 460 (v2, the above meta-regression) and 537 (follow-up). Unreviewed preprints.',
    url: 'https://sportrxiv.org/index.php/server/preprint/view/460',
    unreviewed: true,
  },
  /** R97. */
  schoenfeld2017: {
    reference: 'Schoenfeld BJ, Ogborn D, Krieger JW (2017; online 2016). Dose-response relationship between weekly resistance training volume and increases in muscle mass: a systematic review and meta-analysis. J Sports Sci 35(11):1073–1082.',
    doi: '10.1080/02640414.2016.1210197',
  },
  /** R98. */
  bazvalle2022: {
    reference: 'Baz-Valle E, Balsalobre-Fernández C, Alix-Fages C, Santos-Concejero J (2022). A systematic review of the effects of different resistance training volumes on muscle hypertrophy. J Hum Kinet 81:199–210.',
    doi: '10.2478/hukin-2022-0017',
  },
  /** R99. */
  schoenfeld2017b: {
    reference: 'Schoenfeld BJ, Grgic J, Ogborn D, Krieger JW (2017). Strength and hypertrophy adaptations between low- vs. high-load resistance training: a systematic review and meta-analysis. J Strength Cond Res 31(12):3508–3523.',
    doi: '10.1519/JSC.0000000000002200',
  },
  /** R100. */
  schoenfeld2021: {
    reference: 'Schoenfeld BJ, Grgic J, Van Every DW, Plotkin DL (2021). Loading recommendations for muscle strength, hypertrophy, and local endurance: a re-examination of the repetition continuum. Sports 9(2):32.',
    doi: '10.3390/sports9020032',
  },
  /** R103. */
  scarpelli2022: {
    reference: 'Scarpelli MC, Nóbrega SR, Santanielo N, Alvarez IF, Otoboni GB, Ugrinowitsch C, Libardi CA (2022; online 2020). Muscle hypertrophy response is affected by previous resistance training volume in trained individuals. J Strength Cond Res 36(4):1153–1157.',
    doi: '10.1519/JSC.0000000000003558',
  },
  /** R104. */
  camargo2026: {
    reference: 'Camargo JBB, et al. (2026). Large increases in resistance training volume do not impair muscle hypertrophy or anabolic–catabolic molecular signaling in trained individuals. J Appl Physiol (online 16 July 2026).',
    doi: '10.1152/japplphysiol.00284.2026',
  },
  /** R105. */
  spiering2021: {
    reference: 'Spiering BA, Mujika I, Sharp MA, Foulis SA (2021). Maintaining physical performance: the minimal dose of exercise needed to preserve endurance and strength over time. J Strength Cond Res 35(5):1449–1458.',
    doi: '10.1519/JSC.0000000000003964',
  },
  /** R34. */
  hall2011b: {
    reference: 'Hall KD, Chow CC (2011). Estimating changes in free-living energy intake and its confidence interval. Am J Clin Nutr 94(1):66–74.',
    doi: '10.3945/ajcn.111.014399',
  },
  /** R35. */
  sanghvi2015: {
    reference: 'Sanghvi A, Redman LM, Martin CK, Ravussin E, Hall KD (2015). Validation of an inexpensive and accurate mathematical method to measure long-term changes in free-living energy intake. Am J Clin Nutr 102(2):353–358.',
    doi: '10.3945/ajcn.115.111070',
  },
  /** R37. */
  guo2020: {
    reference: 'Guo P, Rivera DE, Savage JS, Hohman EE, Pauley AM, Leonard KS, Downs DS (2020; online 2018). System identification approaches for energy intake estimation: enhancing interventions for managing gestational weight gain. IEEE Trans Control Syst Technol 28(1):63–78.',
    doi: '10.1109/TCST.2018.2871871',
  },
  /** R38. */
  guo2017: {
    reference: 'Guo P, Rivera DE, Savage JS, Downs DS (2017). State estimation under correlated partial measurement losses: implications for weight control interventions. IFAC-PapersOnLine 50(1):13532–13537 (20th IFAC World Congress). DOI not found — locate manually. Record:.',
    url: 'https://asu.elsevierpure.com/en/publications/state-estimation-under-correlated-partial-measurement-losses-impl/',
  },
  /** R14. */
  nasem2023: {
    reference: 'National Academies of Sciences, Engineering, and Medicine (2023). Dietary Reference Intakes for Energy. Washington, DC: National Academies Press.',
    doi: '10.17226/26818',
  },
  /** R36. */
  lichtman1992: {
    reference: 'Lichtman SW, et al. (1992). Discrepancy between self-reported and actual caloric intake and exercise in obese subjects. N Engl J Med 327(27):1893–1898.',
    doi: '10.1056/NEJM199212313272701',
  },
  /** R40. */
  martins2020: {
    reference: 'Martins C, et al. (2020). Metabolic adaptation is an illusion, only present when participants are in negative energy balance. Am J Clin Nutr 112(5):1212–1218.',
    doi: '10.1093/ajcn/nqaa220',
  },
  /** R54. */
  nunes2022b: {
    reference: 'Nunes CL, et al. (2022). Adaptive thermogenesis after moderate weight loss: magnitude and methodological issues. Eur J Nutr 61(3):1405–1416.',
    doi: '10.1007/s00394-021-02742-6',
  },
  /** R21. */
  acsm2021: {
    reference: "American College of Sports Medicine. ACSM's Guidelines for Exercise Testing and Prescription, 11th ed. Philadelphia: Wolters Kluwer, 2021 (metabolic equations for walking). No DOI.",
  },
  /** R43. */
  martin2015: {
    reference: 'Martin CK, et al. (2015). Efficacy of SmartLoss, a smartphone-based weight loss intervention: results from a randomized controlled trial. Obesity 23(5):935–942.',
    doi: '10.1002/oby.21063',
  },
  /** R46. */
  thomas2014: {
    reference: 'Thomas DM, Martin CK, Redman LM, Heymsfield SB, Lettieri S, Levine JA, Bouchard C, Schoeller DA (2014). Effect of dietary adherence on the body weight plateau: a mathematical model incorporating intermittent compliance with energy intake prescription. Am J Clin Nutr 100(3):787–795.',
    doi: '10.3945/ajcn.113.079822',
  },
  /** R42. */
  macrofactor: {
    reference: 'MacroFactor help centre, "How should I interpret changes to my energy expenditure?" (Unreviewed).',
    url: 'https://help.macrofactorapp.com/en/articles/26-how-should-i-interpret-changes-to-my-energy-expenditure',
    unreviewed: true,
  },
  /** R25. */
  hall2011: {
    reference: 'Hall KD, Sacks G, Chandramohan D, Chow CC, Wang YC, Gortmaker SL, Swinburn BA (2011). Quantification of the effect of energy imbalance on bodyweight. Lancet 378(9793):826–837.',
    doi: '10.1016/S0140-6736(11)60812-X',
  },
  /** R17. */
  iom2005: {
    reference: 'Institute of Medicine (2005). Dietary Reference Intakes for Energy, Carbohydrate, Fiber, Fat, Fatty Acids, Cholesterol, Protein, and Amino Acids. Washington, DC: National Academies Press.',
    doi: '10.17226/10490',
  },
  /** R55. */
  thomas2016: {
    reference: 'Thomas DT, Erdman KA, Burke LM (2016). Position of the Academy of Nutrition and Dietetics, Dietitians of Canada, and the American College of Sports Medicine: nutrition and athletic performance. J Acad Nutr Diet 116(3):501–528.',
    doi: '10.1016/j.jand.2015.12.006',
  },
  /** R56. */
  whittaker2021: {
    reference: 'Whittaker J, Wu K (2021). Low-fat diets and testosterone in men: systematic review and meta-analysis of intervention studies. J Steroid Biochem Mol Biol 210:105878.',
    doi: '10.1016/j.jsbmb.2021.105878',
  },
  /** R57. */
  iraki2019: {
    reference: 'Iraki J, Fitschen P, Espinar S, Helms E (2019). Nutrition recommendations for bodybuilders in the off-season: a narrative review. Sports 7(7):154.',
    doi: '10.3390/sports7070154',
  },
  /** R58. */
  feinman2015: {
    reference: 'Feinman RD, et al. (2015). Dietary carbohydrate restriction as the first approach in diabetes management: critical review and evidence base. Nutrition 31(1):1–13.',
    doi: '10.1016/j.nut.2014.06.011',
  },
  /** R59. */
  henselmans2022: {
    reference: 'Henselmans M, Bjørnsen T, Hedderman R, Vårvik FT (2022). The effect of carbohydrate intake on strength and resistance training performance: a systematic review. Nutrients 14(4):856.',
    doi: '10.3390/nu14040856',
  },
  /** R60. */
  fao2003: {
    reference: 'FAO (2003). Food energy – methods of analysis and conversion factors. FAO Food and Nutrition Paper 77. Rome: FAO.',
    url: 'https://www.fao.org/4/y5022e/y5022e00.htm',
  },
  /** R10. */
  fao2004: {
    reference: 'FAO/WHO/UNU (2004). Human energy requirements: report of a joint FAO/WHO/UNU expert consultation, Rome, 17–24 October 2001. FAO Food and Nutrition Technical Report Series 1. Rome: FAO.',
    url: 'https://www.fao.org/4/y5686e/y5686e00.htm',
  },
  /** R11. */
  pontzer2016: {
    reference: 'Pontzer H, et al. (2016). Constrained total energy expenditure and metabolic adaptation to physical activity in adult humans. Curr Biol 26(3):410–417.',
    doi: '10.1016/j.cub.2015.12.046',
  },
  /** R12. */
  pontzer2012: {
    reference: 'Pontzer H, Raichlen DA, Wood BM, Mabulla AZP, Racette SB, Marlowe FW (2012). Hunter-gatherer energetics and human obesity. PLoS One 7(7):e40503.',
    doi: '10.1371/journal.pone.0040503',
  },
  /** R13. */
  boning2018: {
    reference: 'Böning D (2018). Fat in spite of exercise? An alleged paradigm change results from calculation mistakes (editorial). Dtsch Z Sportmed 69(1):3–4.',
    doi: '10.5960/dzsm.2017.311',
  },
  /** R19. */
  pontzer2021: {
    reference: 'Pontzer H, et al. (2021). Daily energy expenditure through the human life course. Science 373(6556):808–812.',
    doi: '10.1126/science.abe5017',
  },
  /** R4. */
  frankenfield2005: {
    reference: 'Frankenfield D, Roth-Yousey L, Compher C (2005). Comparison of predictive equations for resting metabolic rate in healthy nonobese and obese adults: a systematic review. J Am Diet Assoc 105(5):775–789.',
    doi: '10.1016/j.jada.2005.02.005',
  },
  /** R5. */
  madden2016: {
    reference: 'Madden AM, Mulrooney HM, Shah S (2016). Estimation of energy expenditure using prediction equations in overweight and obese adults: a systematic review. J Hum Nutr Diet 29(4):458–476.',
    doi: '10.1111/jhn.12355',
  },
  /** R47. */
  morton2018: {
    reference: 'Morton RW, et al. (2018). A systematic review, meta-analysis and meta-regression of the effect of protein supplementation on resistance training-induced gains in muscle mass and strength in healthy adults. Br J Sports Med 52(6):376–384.',
    doi: '10.1136/bjsports-2017-097608',
  },
  /** R48. */
  nunes2022: {
    reference: 'Nunes EA, et al. (2022). Systematic review and meta-analysis of protein intake to support muscle mass and function in healthy adults. J Cachexia Sarcopenia Muscle 13(2):795–810.',
    doi: '10.1002/jcsm.12922',
  },
  /** R49. */
  helms2014: {
    reference: 'Helms ER, Zinn C, Rowlands DS, Brown SR (2014). A systematic review of dietary protein during caloric restriction in resistance trained lean athletes: a case for higher intakes. Int J Sport Nutr Exerc Metab 24(2):127–138.',
    doi: '10.1123/ijsnem.2013-0054',
  },
  /** R50. */
  devries2018: {
    reference: 'Devries MC, Sithamparapillai A, Brimble KS, Banfield L, Morton RW, Phillips SM (2018). Changes in kidney function do not differ between healthy adults consuming higher- compared with lower- or normal-protein diets: a systematic review and meta-analysis. J Nutr 148(11):1760–1775.',
    doi: '10.1093/jn/nxy197',
  },
  /** R51. */
  weijs2025: {
    reference: 'Weijs PJM (2025). Protein requirement in obesity. Curr Opin Clin Nutr Metab Care 28(1).',
    doi: '10.1097/MCO.0000000000001087',
  },
  /** R52. */
  dekker2022: {
    reference: 'Dekker IM, van Rijssen NM, Verreijen A, Weijs PJM, de Boer WB, Terpstra D, Kruizenga HM (2022). Calculation of protein requirements: a comparison of calculations based on bodyweight and fat free mass. Clin Nutr ESPEN 48:378–385.',
    doi: '10.1016/j.clnesp.2022.01.014',
  },
  /** R53. */
  bauer2013: {
    reference: 'Bauer J, et al. (2013). Evidence-based recommendations for optimal dietary protein intake in older people: a position paper from the PROT-AGE Study Group. J Am Med Dir Assoc 14(8):542–559.',
    doi: '10.1016/j.jamda.2013.05.021',
  },
  /** R69. */
  jensen2014: {
    reference: 'Jensen MD, et al. (2014; online 2013). 2013 AHA/ACC/TOS guideline for the management of overweight and obesity in adults. Circulation 129(25 Suppl 2):S102–S138.',
    doi: '10.1161/01.cir.0000437739.71477.ee',
  },
  /** R67. */
  niddk: {
    reference: 'National Institute of Diabetes and Digestive and Kidney Diseases. "Very-low-calorie diet" (health dictionary).',
    url: 'https://www.niddk.nih.gov/Dictionary/V/very-low-calorie-diet',
  },
  /** R61. */
  campbell2020: {
    reference: 'Campbell BI, et al. (2020). Intermittent energy restriction attenuates the loss of fat free mass in resistance trained individuals: a randomized controlled trial. J Funct Morphol Kinesiol 5(1):19.',
    doi: '10.3390/jfmk5010019',
  },
  /** R62. */
  peos2021: {
    reference: 'Peos JJ, Helms ER, Fournier PA, Krieger J, Sainsbury A (2021). A 1-week diet break improves muscle endurance during an intermittent dieting regime in adult athletes: a pre-specified secondary analysis of the ICECAP trial. PLoS One 16(2):e0247292.',
    doi: '10.1371/journal.pone.0247292',
  },
  /** R63. */
  helms2014b: {
    reference: 'Helms ER, Aragon AA, Fitschen PJ (2014). Evidence-based recommendations for natural bodybuilding contest preparation: nutrition and supplementation. J Int Soc Sports Nutr 11:20.',
    doi: '10.1186/1550-2783-11-20',
  },
  /** R64. */
  garthe2011: {
    reference: 'Garthe I, Raastad T, Refsnes PE, Koivisto A, Sundgot-Borgen J (2011). Effect of two different weight-loss rates on body composition and strength and power-related performance in elite athletes. Int J Sport Nutr Exerc Metab 21(2):97–104.',
    doi: '10.1123/ijsnem.21.2.97',
  },
  /** R65. */
  purcell2014: {
    reference: 'Purcell K, Sumithran P, Prendergast LA, Bouniu CJ, Delbridge E, Proietto J (2014). The effect of rate of weight loss on long-term weight management: a randomised controlled trial. Lancet Diabetes Endocrinol 2(12):954–962.',
    doi: '10.1016/S2213-8587(14)70200-1',
  },
  /** R66. */
  helms2023: {
    reference: 'Helms ER, et al. (2023). Effect of small and large energy surpluses on strength, muscle, and skinfold thickness in resistance-trained individuals: a parallel groups design. Sports Med Open 9:102.',
    doi: '10.1186/s40798-023-00651-y',
  },
  /** R23. */
  wishnofsky1958: {
    reference: 'Wishnofsky M (1958). Caloric equivalents of gained or lost weight. Am J Clin Nutr 6(5):542–546.',
    doi: '10.1093/ajcn/6.5.542',
  },
  /** R24. */
  hall2008: {
    reference: 'Hall KD (2008). What is the required energy deficit per unit weight loss? Int J Obes 32(3):573–576.',
    doi: '10.1038/sj.ijo.0803720',
  },
  /** R45. */
  guo2018: {
    reference: 'Guo J, Brager DC, Hall KD (2018). Simulating long-term human weight-loss dynamics in response to calorie restriction. Am J Clin Nutr 107(4):558–565.',
    doi: '10.1093/ajcn/nqx080',
  },
  /** R26. */
  hall2007: {
    reference: "Hall KD (2007). Body fat and fat-free mass inter-relationships: Forbes's theory revisited. Br J Nutr 97(6):1059–1063.",
    doi: '10.1017/S0007114507691946',
  },
  /** R27. */
  forbes1987: {
    reference: 'Forbes GB (1987). Lean body mass–body fat interrelationships in humans. Nutr Rev 45(8):225–231.',
    doi: '10.1111/j.1753-4887.1987.tb02684.x',
  },
  /** R28. */
  heymsfield2012: {
    reference: 'Heymsfield SB, et al. (2012). Energy content of weight loss: kinetic features during voluntary caloric restriction. Metabolism 61(7):937–943.',
    doi: '10.1016/j.metabol.2011.11.012',
  },
  /** R29. */
  kreitzman1992: {
    reference: 'Kreitzman SN, Coxon AY, Szaz KF (1992). Glycogen storage: illusions of easy weight loss, excessive weight regain, and distortions in estimates of body composition. Am J Clin Nutr 56(1 Suppl):292S–293S.',
    doi: '10.1093/ajcn/56.1.292S',
  },
  /** R83. */
  acsm2009: {
    reference: 'American College of Sports Medicine (2009). Progression models in resistance training for healthy adults (position stand). Med Sci Sports Exerc 41(3):687–708.',
    doi: '10.1249/MSS.0b013e3181915670',
  },
  /** R79. */
  plotkin2022: {
    reference: 'Plotkin D, et al. (2022). Progressive overload without progressing load? The effects of load or repetition progression on muscular adaptations. PeerJ 10:e14142.',
    doi: '10.7717/peerj.14142',
  },
  /** R80. */
  helms2018: {
    reference: 'Helms ER, et al. (2018). RPE vs. percentage 1RM loading in periodized programs matched for sets and repetitions. Front Physiol 9:247.',
    doi: '10.3389/fphys.2018.00247',
  },
  /** R88. */
  rippetoe2011: {
    reference: 'Rippetoe M. Starting Strength: Basic Barbell Training, 3rd ed. Wichita Falls, TX: Aasgaard, 2011. No DOI; Unreviewed (practitioner book).',
    unreviewed: true,
  },
  /** R89. */
  wendler2009: {
    reference: 'Wendler J. 5/3/1: The Simplest and Most Effective Training System for Raw Strength. Jim Wendler LLC, 2009. No DOI; Unreviewed (practitioner book).',
    unreviewed: true,
  },
  /** R90. */
  ribeiro2020: {
    reference: 'Ribeiro B, Pereira A, Neves PP, et al. (2020). The role of specific warm-up during bench press and squat exercises: a novel approach. Int J Environ Res Public Health 17(18):6882.',
    doi: '10.3390/ijerph17186882',
  },
  /** R91. */
  ribeiro2021: {
    reference: 'Ribeiro B, et al. (2021). Specific warm-up enhances movement velocity during bench press and squat resistance training. J Mens Health 17(4):226–233.',
    doi: '10.31083/jomh.2021.069',
  },
  /** R92. */
  singer2024: {
    reference: 'Singer A, et al. (2024). Give it a rest: a systematic review with Bayesian meta-analysis on the effect of inter-set rest interval duration on muscle hypertrophy. Front Sports Act Living 6:1429789.',
    doi: '10.3389/fspor.2024.1429789',
  },
  /** R1. */
  mifflin1990: {
    reference: 'Mifflin MD, St Jeor ST, Hill LA, Scott BJ, Daugherty SA, Koh YO (1990). A new predictive equation for resting energy expenditure in healthy individuals. Am J Clin Nutr 51(2):241–247.',
    doi: '10.1093/ajcn/51.2.241',
  },
  /** R2. */
  roza1984: {
    reference: 'Roza AM, Shizgal HM (1984). The Harris Benedict equation reevaluated: resting energy requirements and the body cell mass. Am J Clin Nutr 40(1):168–182.',
    doi: '10.1093/ajcn/40.1.168',
  },
  /** R8. */
  cunningham1980: {
    reference: 'Cunningham JJ (1980). A reanalysis of the factors influencing basal metabolic rate in normal adults. Am J Clin Nutr 33(11):2372–2374.',
    doi: '10.1093/ajcn/33.11.2372',
  },
  /** R6. */
  oneill2023: {
    reference: "O'Neill JER, Corish CA, Horner K (2023). Accuracy of resting metabolic rate prediction equations in athletes: a systematic review with meta-analysis. Sports Med 53(12):2373–2398.",
    doi: '10.1007/s40279-023-01896-z',
  },
  /** R7. */
  tinsley2019: {
    reference: 'Tinsley GM, Graybeal AJ, Moore ML (2019). Resting metabolic rate in muscular physique athletes: validity of existing methods and development of new prediction equations. Appl Physiol Nutr Metab 44(4):397–406.',
    doi: '10.1139/apnm-2018-0412',
  },
  /** R9. */
  tenHaaf2014: {
    reference: 'ten Haaf T, Weijs PJM (2014). Resting energy expenditure prediction in recreational athletes of 18–35 years: confirmation of Cunningham equation and an improved weight-based alternative. PLoS One 9(10):e108460.',
    doi: '10.1371/journal.pone.0108460',
  },
  /** R20. */
  westerterp2004: {
    reference: 'Westerterp KR (2004). Diet induced thermogenesis. Nutr Metab (Lond) 1:5.',
    doi: '10.1186/1743-7075-1-5',
  },
  /** R124. */
  sharif2021: {
    reference: 'Sharif MA, Shu SB (2021). Nudging persistence after failure through emergency reserves. Organ Behav Hum Decis Process 163:17–29.',
    doi: '10.1016/j.obhdp.2019.01.004',
  },
} as const satisfies Record<string, Citation>;
