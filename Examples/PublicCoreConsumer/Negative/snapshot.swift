import ContentCollectionsCore
func forbidden(_ snapshot: ContentBudgetSnapshot) { snapshot.spent[.workUnits] = 0 }
