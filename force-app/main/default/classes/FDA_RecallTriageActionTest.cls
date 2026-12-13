@IsTest
private class FDA_RecallTriageActionTest {

    private class TriageSuccessMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            System.assertEquals('POST', req.getMethod(), 'Expected POST request to /triage');
            System.assertEquals('callout:FDA_Triage_Service/triage', req.getEndpoint(), 'Expected Named Credential endpoint');
            System.assertEquals('test-service-key', req.getHeader('X-Service-Key'), 'Expected X-Service-Key header when overridden');

            Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(req.getBody());
            List<Object> invList = (List<Object>) body.get('inventory_list');
            System.assertNotEquals(null, invList, 'Expected inventory_list in /triage request body');
            System.assert(!invList.isEmpty(), 'Expected at least one inventory item in /triage request body');

            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setHeader('Content-Type', 'application/json');
            res.setBody(JSON.serialize(new Map<String, Object>{
                'overall_severity' => 'CRITICAL_IMMEDIATE',
                'clinical_summary' => 'Matches active clinic lot in Code Info.',
                'confidence_score' => 0.94,
                'requires_human_review' => true,
                'matched_assets' => new List<Object>{
                    new Map<String, Object>{
                        'lot' => 'LOT-778',
                        'match_type' => 'exact_lot'
                    }
                }
            }));
            return res;
        }
    }

    private class TriageServerErrorMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(503);
            res.setBody('{"detail":"Service unavailable"}');
            return res;
        }
    }

    @IsTest
    static void testTriageRecallUpdatesFieldsWithExplicitInventory() {
        FDA_Recall__c recallRec = new FDA_Recall__c(
            Name = 'R-2026-001',
            Recall_Number__c = 'R-2026-001',
            Product_Type__c = 'Devices',
            Classification__c = 'Class I',
            Product_Description__c = 'Sterile Infusion Set',
            Reason_for_Recall__c = 'Particulate matter in fluid path',
            Code_Info__c = 'Lot LOT-778 Exp 2027-05',
            Distribution_Pattern__c = 'Nationwide'
        );
        insert recallRec;

        FDA_RecallTriageAction.testServiceKeyOverride = 'test-service-key';
        Test.setMock(HttpCalloutMock.class, new TriageSuccessMock());

        FDA_RecallTriageAction.Request req = new FDA_RecallTriageAction.Request();
        req.recallId = recallRec.Id;
        req.inventoryJson = '[{"lot":"LOT-778","quantity":5}]';

        Test.startTest();
        List<FDA_RecallTriageAction.Response> responses =
            FDA_RecallTriageAction.triageRecalls(new List<FDA_RecallTriageAction.Request>{ req });
        Test.stopTest();

        System.assertEquals(1, responses.size(), 'Expected one invocable response');
        System.assertEquals(true, responses[0].isSuccess, 'Expected success flag');
        System.assertEquals('CRITICAL_IMMEDIATE', responses[0].overallSeverity);
        System.assertEquals(true, responses[0].requiresHumanReview);

        FDA_Recall__c updated = [
            SELECT AI_Severity__c, AI_Clinical_Summary__c, AI_Confidence_Score__c,
                   Requires_Human_Review__c, AI_Matched_Assets_JSON__c
            FROM FDA_Recall__c
            WHERE Id = :recallRec.Id
        ];
        System.assertEquals('CRITICAL_IMMEDIATE', updated.AI_Severity__c);
        System.assertEquals('Matches active clinic lot in Code Info.', updated.AI_Clinical_Summary__c);
        System.assertEquals(0.94, updated.AI_Confidence_Score__c);
        System.assertEquals(true, updated.Requires_Human_Review__c);
        System.assert(updated.AI_Matched_Assets_JSON__c.contains('LOT-778'), 'Expected serialized matched assets');
    }

    @IsTest
    static void testTriageRecallLoadsAssetInventoryWhenBlank() {
        FDA_Recall__c recallRec = new FDA_Recall__c(
            Name = 'R-2026-003',
            Recall_Number__c = 'R-2026-003',
            Product_Type__c = 'Devices',
            Classification__c = 'Class I',
            Product_Description__c = 'Infusion Pump Module',
            Code_Info__c = 'Lot LOT-A122-EXP2027'
        );
        insert recallRec;

        FDA_RecallTriageAction.testServiceKeyOverride = 'test-service-key';
        FDA_RecallTriageAction.testDefaultInventoryOverride = new List<Map<String, Object>>{
            new Map<String, Object>{
                'asset_name' => 'ICU Infusion Pump #04',
                'lot_or_serial' => 'LOT-A122-EXP2027',
                'product_name' => 'Alaris Pump Module Model 8100',
                'product_code' => '8100-US'
            }
        };
        Test.setMock(HttpCalloutMock.class, new TriageSuccessMock());

        FDA_RecallTriageAction.Request req = new FDA_RecallTriageAction.Request();
        req.recallId = recallRec.Id;

        Test.startTest();
        List<FDA_RecallTriageAction.Response> responses =
            FDA_RecallTriageAction.triageRecalls(new List<FDA_RecallTriageAction.Request>{ req });
        Test.stopTest();

        System.assertEquals(1, responses.size());
        System.assertEquals(true, responses[0].isSuccess);
    }

    @IsTest
    static void testTriageRecallHttpError() {
        FDA_Recall__c recallRec = new FDA_Recall__c(
            Name = 'R-2026-002',
            Recall_Number__c = 'R-2026-002',
            Product_Type__c = 'Devices',
            Classification__c = 'Class II'
        );
        insert recallRec;

        FDA_RecallTriageAction.testEndpointOverride = 'https://example-triage.test/triage';
        FDA_RecallTriageAction.testServiceKeyOverride = 'test-service-key';
        Test.setMock(HttpCalloutMock.class, new TriageServerErrorMock());

        FDA_RecallTriageAction.Request req = new FDA_RecallTriageAction.Request();
        req.recallId = recallRec.Id;

        Test.startTest();
        List<FDA_RecallTriageAction.Response> responses =
            FDA_RecallTriageAction.triageRecalls(new List<FDA_RecallTriageAction.Request>{ req });
        Test.stopTest();

        System.assertEquals(1, responses.size());
        System.assertEquals(false, responses[0].isSuccess);
        System.assert(responses[0].message.contains('503'), 'Expected HTTP status code in error message');
    }
}