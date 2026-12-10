import SwiftUI

/// Keep exact control/screen names localizable and semibold inside a single
/// localized sentence. Text interpolation preserves reading order and avoids
/// exposing literal Markdown or splitting a sentence into accessibility items.
enum FeatureReference {
    static var mainList: Text { Text("Main list").fontWeight(.semibold) }
    static var allPeople: Text { Text("All people").fontWeight(.semibold) }
    static var showOnMainList: Text { Text("Show on main list").fontWeight(.semibold) }
    static var clearSearchAndFilters: Text { Text("Clear search and filters").fontWeight(.semibold) }
    static var edit: Text { Text("Edit").fontWeight(.semibold) }
    static var editPerson: Text { Text("Edit person").fontWeight(.semibold) }
    static var save: Text { Text("Save").fontWeight(.semibold) }
    static var cancel: Text { Text("Cancel").fontWeight(.semibold) }
    static var importAction: Text { Text("Import").fontWeight(.semibold) }
    static var importAndSave: Text { Text("Import and Save").fontWeight(.semibold) }
    static var includeContactsPhoto: Text { Text("Include eligible Contacts photo").fontWeight(.semibold) }
    static var friend: Text { Text("Friend").fontWeight(.semibold) }
    static var family: Text { Text("Family").fontWeight(.semibold) }
    static var colleague: Text { Text("Colleague").fontWeight(.semibold) }
    static var familyTree: Text { Text("Family tree").fontWeight(.semibold) }
    static var thisIsMe: Text { Text("This is me").fontWeight(.semibold) }
}

enum FeatureHelp {
    static var newLinkedPerson: Text {
        Text("After saving, find them in \(FeatureReference.allPeople) or in linked profiles. Turn on \(FeatureReference.showOnMainList) to also include them on the \(FeatureReference.mainList).")
    }
    static var listInclusion: Text {
        Text("Turn on \(FeatureReference.showOnMainList) to include this person on the \(FeatureReference.mainList). They’re in \(FeatureReference.allPeople) either way. Categories don’t change list membership.")
    }
    static var directPerson: Text {
        Text("\(FeatureReference.friend), \(FeatureReference.family) and \(FeatureReference.colleague) are optional categories. You don’t need a category to show someone on the \(FeatureReference.mainList).")
    }
}
