import JSON
import ContentCollectionsCore
func forbidden(_ allowance: ContentBudgetAllowance) throws { _ = try allowance.parseJSON([], limits: .balanced) }
