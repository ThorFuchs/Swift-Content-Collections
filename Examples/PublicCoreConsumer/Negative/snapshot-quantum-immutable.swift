import ContentCollectionsCore
func forbidden(_ snapshot: inout ContentBudgetSnapshot) { snapshot.cancellationQuantum = 1 }
