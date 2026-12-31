---
name: creating-model
description: Create or change a Codable model in the SwiftUI app, including one stored in Firestore. Use when asked for a model, or to add a field to one.
---

# Creating or changing a model

A client drops a document it cannot decode, without an error. So a careless model change loses a person's data.

## A field on a model that is stored

- Add it as **optional**, with its own `CodingKeys` case. Never rename, retype or remove a stored field, and never make
  an optional one required.
- Look for the field in the other clients first (`mobile/src/models/`). If it exists, use its exact name and type.
- Set it in the model's `full` sample in `CompoundUnitTests/Contracts/`, add it to `contracts/firestore/<model>/full.json`
  and `legacy-null-optionals.json` if there is one, and add it to `mobile/src/models/` and the Dart model. All three
  contract tests must pass. **Write nothing with the model until they do.**
- If a save can clear it, read about `ReplacesClearedFields` in `CLAUDE.md`.

## A new model

Models live beside their manager, in `Compound/Managers/<Area>/Models/`.

```swift
import Foundation

struct FooModel: DataSyncModelProtocol, Equatable {
    let id: String
    let authorId: String
    var note: String?
    let dateCreated: Date

    enum CodingKeys: String, CodingKey {
        case id
        case authorId = "author_id"
        case note
        case dateCreated = "date_created"
    }

    var eventParameters: [String: Any] {
        ["foo_\(CodingKeys.id.rawValue)": id]
    }

    static var mock: FooModel { mocks[0] }

    static var mocks: [FooModel] {
        [FooModel(id: "mock-1", authorId: UserModel.mock.userId, dateCreated: .now)]
    }
}
```

- `CodingKeys` maps every Swift name to its snake_case field.
- `DataSyncModelProtocol` is for one that a sync engine stores. Anything else is `Codable, Sendable`.
- Make a field required only when the document means nothing without it.
- A stored enum must decode a value it does not know, because a newer build may write one. Look at how the enums in
  `contracts/firestore/enums.json` are read.
- `eventParameters` never carries health figures, names or emails.
- A new stored model needs a `contracts/firestore/` folder with `full` and `minimal`, an entry in
  `FirestoreContractTests`, and a Firestore rule. The rule changes the backend, so ask the owner.
