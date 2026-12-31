//
//  Constants+LibraryPictures.swift
//  Compound
//

import Foundation

extension Constants {

    /// The picture only this app has for an exercise of this name, if there is one.
    static func libraryPicture(for exerciseName: String) -> String? {
        libraryPictures[exerciseName.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)]
    }

    /// The library's exercises whose catalog entry names no picture, and the picture Compound has of each.
    /// The catalog is shared with the other clients, so the names are here and not in it.
    static let libraryPictures: [String: String] = [
        "45° back extension": "45DegreeBackExtension",
        "bench dip": "BenchDip",
        "cable concentration curl": "CableConcentrationCurl",
        "cable fly": "CableFly",
        "cable hip abduction": "CableHipAbduction",
        "cable hip adduction": "CableHipAdduction",
        "cable lat pullover": "CableLatPullover",
        "cable pull-through": "CablePullThrough",
        "cable rope pushdown": "CableRopePushdown",
        "cable shoulder press": "CableShoulderPress",
        "cable wrist curl": "CableWristCurl",
        "cable wrist extension": "CableWristExtension",
        "cable y-raise": "CableYRaise",
        "chest-supported dumbbell row": "ChestSupportedDumbbellRow",
        "chest-supported machine row": "ChestSupportedMachineRow",
        "close-grip pull-up": "CloseGripPullUp",
        "copenhagen hip adduction": "CopenhagenHipAdduction",
        "donkey calf raise": "DonkeyCalfRaise",
        "dual-handle elbows-out cable row": "DualHandleElbowsOutCableRow",
        "dumbbell curl": "DumbbellCurl",
        "dumbbell hammer curl": "DumbbellHammerCurl",
        "dumbbell lateral raise": "DumbbellLateralRaise",
        "dumbbell preacher curl": "DumbbellPreacherCurl",
        "dumbbell pullover": "DumbbellPullover",
        "dumbbell romanian deadlift": "DumbbellRomanianDeadlift",
        "dumbbell shrug": "DumbbellShrug",
        "dumbbell skull crusher": "DumbbellSkullCrusher",
        "dumbbell static lunge": "DumbbellStaticLunge",
        "dumbbell step-up": "DumbbellStepUp",
        "dumbbell triceps kickback": "DumbbellTricepsKickback",
        "dumbbell walking lunge": "DumbbellWalkingLunge",
        "dumbbell wrist curl": "DumbbellWristCurl",
        "dumbbell wrist extension": "DumbbellWristExtension",
        "ez-bar curl": "EzBarCurl",
        "glute kickback": "GluteKickback",
        "glute-ham raise": "GluteHamRaise",
        "goblet squat": "GobletSquat",
        "hanging leg raise": "HangingLegRaise",
        "helms row": "HelmsRow",
        "incline dumbbell curl": "InclineDumbbellCurl",
        "incline dumbbell y-raise": "InclineDumbbellYRaise",
        "katana triceps extension": "KatanaTricepsExtension",
        "lateral band walk": "LateralBandWalk",
        "lean-in dumbbell lateral raise": "LeanInDumbbellLateralRaise",
        "long-lever plank": "LongLeverPlank",
        "lying reverse dumbbell fly": "LyingReverseDumbbellFly",
        "machine chest press": "MachineChestPress",
        "machine lat pullover": "MachineLatPullover",
        "machine lateral raise": "MachineLateralRaise",
        "machine pulldown": "MachinePulldown",
        "machine shrug": "MachineShrug",
        "meadows row": "MeadowsRow",
        "modified candlestick": "ModifiedCandlestick",
        "nordic hamstring curl": "NordicHamstringCurl",
        "pull-up": "PullUp",
        "reverse cable crossover": "ReverseCableCrossover",
        "reverse nordic": "ReverseNordic",
        "roman chair leg raise": "RomanChairLegRaise",
        "seated high cable curl": "SeatedHighCableCurl",
        "seated smith machine shoulder press": "SeatedSmithMachineShoulderPress",
        "single arm cable lat pulldown": "SingleArmCableLatPulldown",
        "single arm reverse pec deck": "SingleArmReversePecDeck",
        "single-arm machine lateral raise": "SingleArmMachineLateralRaise",
        "sissy squat": "SissySquat",
        "smith machine bench press": "SmithMachineBenchPress",
        "smith machine row": "SmithMachineRow",
        "smith machine static lunge": "SmithMachineStaticLunge",
        "standing calf raise": "StandingCalfRaise",
        "stiff-leg deadlift": "StiffLegDeadlift",
        "swiss ball rollout": "SwissBallRollout",
        "weighted crunch": "WeightedCrunch",
        "weighted decline crunch": "WeightedDeclineCrunch"
    ]
}
