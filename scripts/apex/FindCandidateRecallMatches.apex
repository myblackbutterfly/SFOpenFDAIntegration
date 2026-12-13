// FindCandidateRecallMatches.apex
// Queries Class I and Class II FDA_Recall__c records and compares them against
// active Asset inventory records by keyword, product code, and serial/lot token overlap.
// Useful for deterministic, auditable candidate selection during end-to-end triage testing.

List<FDA_Recall__c> recalls = [
    SELECT Id, Name, Recall_Number__c, Classification__c, Product_Description__c, Code_Info__c, Alert_Checked__c
    FROM FDA_Recall__c
    WHERE Classification__c IN ('Class I', 'Class II')
    ORDER BY CreatedDate DESC
    LIMIT 100
];

List<Asset> assets = [
    SELECT Id, Name, ProductCode, SerialNumber, Description
    FROM Asset
    WHERE IsDeleted = FALSE
    LIMIT 500
];

Integer matchCount = 0;

for (FDA_Recall__c r : recalls) {
    String hay = ((r.Product_Description__c == null ? '' : r.Product_Description__c) + ' ' +
                  (r.Code_Info__c == null ? '' : r.Code_Info__c)).toLowerCase();
    for (Asset a : assets) {
        for (String token : new List<String>{ a.Name, a.ProductCode, a.SerialNumber }) {
            if (!String.isBlank(token) && token.length() >= 4 && hay.contains(token.toLowerCase())) {
                matchCount++;
                System.debug(LoggingLevel.WARN, 'MATCH -> Recall: ' + r.Recall_Number__c +
                    ' (' + r.Classification__c + ') | Asset: ' + a.Name + ' | Token: ' + token +
                    ' | RecallId: ' + r.Id);
            }
        }
    }
}

System.debug(LoggingLevel.WARN, 'Total candidate matches found: ' + matchCount);