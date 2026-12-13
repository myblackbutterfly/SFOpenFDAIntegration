@IsTest
private class FDA_RecallAlertActionTest {

    @IsTest
    static void testActionableTriageCreatesCaseAndMarksChecked() {
        List<FDA_Recall__c> seedRecalls = new List<FDA_Recall__c>{
            new FDA_Recall__c(
                Name = 'Z-4001-2026',
                Recall_Number__c = 'Z-4001-2026',
                Product_Type__c = 'Devices',
                Recalling_Firm__c = 'Acme MedTech Inc.',
                Product_Description__c = 'Infusion Pump Module',
                Reason_for_Recall__c = 'Firmware timing drift',
                Code_Info__c = 'Serials SN-1000 through SN-1250',
                Alert_Checked__c = false,
                AI_Severity__c = 'CRITICAL_IMMEDIATE',
                AI_Confidence_Score__c = 0.96,
                AI_Clinical_Summary__c = 'Matches clinic pump SN-1042; immediate quarantine advised.',
                Requires_Human_Review__c = true,
                AI_Matched_Assets_JSON__c = '[{"assetId":"02i000000000001","matchType":"EXACT_SERIAL"}]'
            ),
            new FDA_Recall__c(
                Name = 'Z-4002-2026',
                Recall_Number__c = 'Z-4002-2026',
                Product_Type__c = 'Devices',
                Recalling_Firm__c = 'Other Device Co.',
                Product_Description__c = 'Diagnostic Probe',
                Reason_for_Recall__c = 'Minor packaging typo',
                Code_Info__c = 'Lot LOT-001',
                Alert_Checked__c = false,
                AI_Severity__c = 'LOW_OR_NONE',
                AI_Confidence_Score__c = 0.92,
                AI_Clinical_Summary__c = 'No matching clinic inventory.',
                Requires_Human_Review__c = false,
                AI_Matched_Assets_JSON__c = '[]'
            ),
            new FDA_Recall__c(
                Name = 'Z-4003-2026',
                Recall_Number__c = 'Z-4003-2026',
                Product_Type__c = 'Devices',
                Recalling_Firm__c = 'Already Processed Co.',
                Product_Description__c = 'Sensor Lead',
                Reason_for_Recall__c = 'Adhesive lot issue',
                Code_Info__c = 'Lot LOT-999',
                Alert_Checked__c = true,
                AI_Severity__c = 'CRITICAL_IMMEDIATE',
                AI_Confidence_Score__c = 0.99,
                AI_Clinical_Summary__c = 'Previously evaluated.',
                Requires_Human_Review__c = false,
                AI_Matched_Assets_JSON__c = '[]'
            )
        };
        insert seedRecalls;

        FDA_RecallAlertAction.Request req = new FDA_RecallAlertAction.Request();
        req.batchLimit = 20;
        req.createCases = true;

        Test.startTest();
        List<FDA_RecallAlertAction.Response> responses =
            FDA_RecallAlertAction.getActionableRecallText(new List<FDA_RecallAlertAction.Request>{ req });
        Test.stopTest();

        System.assertEquals(1, responses.size(), 'Should return a single response wrapper');
        System.assert(String.isBlank(responses[0].errorMessage), 'Should not produce an error');
        System.assertEquals(1, responses[0].casesCreated, 'Should create one Case for the actionable unchecked recall');
        System.assert(responses[0].notification.contains('Z-4001-2026'), 'Notification should include actionable recall');
        System.assert(!responses[0].notification.contains('Z-4002-2026'), 'Notification should exclude non-actionable recall');

        List<Case> createdCases = [SELECT Id, Subject, Priority FROM Case WHERE Subject LIKE '%Z-4001-2026%'];
        System.assertEquals(1, createdCases.size(), 'Case should be inserted for Z-4001-2026');
        System.assertEquals('High', createdCases[0].Priority, 'CRITICAL_IMMEDIATE should map to High priority');

        Map<String, FDA_Recall__c> afterByNumber = new Map<String, FDA_Recall__c>();
        for (FDA_Recall__c r : [
            SELECT Recall_Number__c, Alert_Checked__c
            FROM FDA_Recall__c
            WHERE Recall_Number__c IN ('Z-4001-2026', 'Z-4002-2026')
        ]) {
            afterByNumber.put(r.Recall_Number__c, r);
        }

        System.assertEquals(true, afterByNumber.get('Z-4001-2026').Alert_Checked__c, 'Actionable recall should be marked checked');
        System.assertEquals(false, afterByNumber.get('Z-4002-2026').Alert_Checked__c, 'Non-actionable recall without a Case should remain Alert_Checked__c = false');

    }

    @IsTest
    static void testNoActionableUncheckedRecalls() {
        FDA_RecallAlertAction.Request req = new FDA_RecallAlertAction.Request();
        req.batchLimit = 10;
        req.createCases = true;

        Test.startTest();
        List<FDA_RecallAlertAction.Response> responses =
            FDA_RecallAlertAction.getActionableRecallText(new List<FDA_RecallAlertAction.Request>{ req });
        Test.stopTest();

        System.assertEquals(1, responses.size(), 'Should return a single response wrapper');
        System.assertEquals(0, responses[0].casesCreated, 'Should create zero Cases');
        System.assertEquals('No new actionable recalls found.', responses[0].notification, 'Should report no new actionable recalls');
    }
}