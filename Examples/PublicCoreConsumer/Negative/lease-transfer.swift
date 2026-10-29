import ContentCollectionsCore
func forbidden(_ lease: ContentBudgetLease, _ budget: any ContentBudgetContext) throws { _ = try lease.transferToResident(minimumBytes: 0, budget: budget) }
