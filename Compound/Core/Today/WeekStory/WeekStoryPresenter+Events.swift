//
//  WeekStoryPresenter+Events.swift
//  Compound
//

import Foundation

extension WeekStoryPresenter {

    /// Each carries the chapter it happened in, so that where people leave can be read.
    enum Event: LoggableEvent {
        case onAppear(isCheckIn: Bool, chapters: [WeekStory.Chapter])
        case onDisappear(chapter: WeekStory.Chapter, completed: Bool)
        case chapterShown(chapter: WeekStory.Chapter)
        case dismissed(chapter: WeekStory.Chapter)
        case weighInSkipped
        case targetAccepted(proposal: TargetProposal)
        case saveStart(action: String)
        case saveSuccess(action: String)
        case saveFail(action: String, error: Error)
        case completed(weekStart: Date)
        case completeFail(error: Error)
        case sharePressed

        var eventName: String {
            switch self {
            case .onAppear:       return "WeekStoryView_Appear"
            case .onDisappear:    return "WeekStoryView_Disappear"
            case .chapterShown:   return "WeekStoryView_Chapter_Shown"
            case .dismissed:      return "WeekStoryView_Dismissed"
            case .weighInSkipped: return "WeekStoryView_WeighIn_Skip"
            case .targetAccepted: return "WeekStoryView_Target_Accept"
            case .saveStart:      return "WeekStoryView_Save_Start"
            case .saveSuccess:    return "WeekStoryView_Save_Success"
            case .saveFail:       return "WeekStoryView_Save_Fail"
            case .completed:      return "WeekStoryView_Completed"
            case .completeFail:   return "WeekStoryView_Complete_Fail"
            case .sharePressed:   return "WeekStoryView_Share_Press"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(let isCheckIn, let chapters):
                return ["is_check_in": isCheckIn, "chapters": chapters.map(\.rawValue).joined(separator: ",")]
            case .onDisappear(let chapter, let completed):
                return ["chapter": chapter.rawValue, "check_in_completed": completed]
            case .chapterShown(let chapter), .dismissed(let chapter):
                return ["chapter": chapter.rawValue]
            case .targetAccepted(let proposal):
                return [
                    "proposal_current_kcal": proposal.currentTargetKcal,
                    "proposal_proposed_kcal": proposal.proposedTargetKcal,
                    "proposal_expenditure_kcal": proposal.expenditureKcal,
                    "proposal_reason": proposal.reason.rawValue
                ]
            case .saveStart(let action), .saveSuccess(let action):
                return ["action": action]
            case .saveFail(let action, let error):
                return error.eventParameters.merging(["action": action]) { _, new in new }
            case .completed(let weekStart):
                return ["check_in_week_start": weekStart]
            case .completeFail(let error):
                return error.eventParameters
            case .weighInSkipped, .sharePressed:
                return nil
            }
        }

        var type: LogType {
            switch self {
            case .saveFail, .completeFail: return .severe
            default: return .analytic
            }
        }
    }
}
