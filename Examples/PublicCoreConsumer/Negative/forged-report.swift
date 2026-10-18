import JSON
import ContentCollectionsCore
func forbidden(_ allowance: ContentBudgetAllowance, _ report: JSONOperationReport<JSON>) throws { try allowance.settle(report: report) }
