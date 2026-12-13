@isTest
private class FDA_RecallFetchActionTest {

    private class OpenFDARecallMock implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setHeader('Content-Type', 'application/json');
            res.setStatusCode(200);

            String endpoint = req.getEndpoint();
            if (endpoint != null && endpoint.contains('/device/enforcement.json')) {
                res.setBody('{' +
                    '"results": [' +
                        '{' +
                            '"recall_number": "Z-2001-2026",' +
                            '"recalling_firm": "Acme MedTech Inc.",' +
                            '"product_description": "Infusion Pump Module",' +
                            '"reason_for_recall": "Firmware timing drift",' +
                            '"classification": "Class II",' +
                            '"status": "Ongoing",' +
                            '"distribution_pattern": "Nationwide",' +
                            '"product_quantity": "250 units",' +
                            '"code_info": "Serials SN-1000 through SN-1250; excludes SN-1111",' +
                            '"product_type": "Devices",' +
                            '"voluntary_mandated": "Voluntary: Firm Initiated",' +
                            '"initial_firm_notification": "Letter",' +
                            '"city": "Berkeley",' +
                            '"state": "CA",' +
                            '"country": "US",' +
                            '"postal_code": "94704",' +
                            '"event_id": "EVT-2001",' +
                            '"report_date": "20261115",' +
                            '"recall_initiation_date": "20261110",' +
                            '"center_classification_date": "20261114",' +
                            '"termination_date": ""' +
                        '}' +
                    ']' +
                '}');
            } else if (endpoint != null && endpoint.contains('/drug/enforcement.json')) {
                res.setBody('{' +
                    '"results": [' +
                        '{' +
                            '"recall_number": "D-3001-2026",' +
                            '"recalling_firm": "Bay Area Biologics LLC",' +
                            '"product_description": "Sterile Saline Flush Syringe",' +
                            '"reason_for_recall": "Subpotent preservative",' +
                            '"classification": "Class I",' +
                            '"status": "Ongoing",' +
                            '"distribution_pattern": "CA, OR, WA",' +
                            '"product_quantity": "5000 syringes",' +
                            '"code_info": "Lot LOT-88A, Exp 2027-06",' +
                            '"product_type": "Drugs",' +
                            '"voluntary_mandated": "Voluntary: Firm Initiated",' +
                            '"initial_firm_notification": "Telephone",' +
                            '"city": "Oakland",' +
                            '"state": "CA",' +
                            '"country": "US",' +
                            '"postal_code": "94612",' +
                            '"event_id": "EVT-3001",' +
                            '"report_date": "20261120",' +
                            '"recall_initiation_date": "20261118",' +
                            '"center_classification_date": "20261119",' +
                            '"termination_date": ""' +
                        '}' +
                    ']' +
                '}');
            } else {
                res.setBody('{"results": []}');
            }

            return res;
        }
    }

    @isTest
    static void testFetchDeviceAndDrugRecallsSuccess() {
        Test.setMock(HttpCalloutMock.class, new OpenFDARecallMock());

        FDA_RecallFetchAction.Request req = new FDA_RecallFetchAction.Request();
        req.recordLimit = 50;
        req.startDateOverride = Date.today().addDays(-60);

        Test.startTest();
        List<FDA_RecallFetchAction.Response> responses =
            FDA_RecallFetchAction.fetchRecalls(new List<FDA_RecallFetchAction.Request>{ req });
        Test.stopTest();

        System.assertNotEquals(null, responses, 'Response list should not be null');
        System.assertEquals(1, responses.size(), 'Should return a single response wrapper');
        System.assertEquals(true, responses[0].isSuccess, 'Fetch operation should succeed');
        System.assertEquals(2, responses[0].recordsProcessed, 'Should upsert both device and drug recalls');

        Map<String, FDA_Recall__c> recallsByNumber = new Map<String, FDA_Recall__c>();
        for (FDA_Recall__c r : [
            SELECT Recall_Number__c, Code_Info__c, Product_Type__c
            FROM FDA_Recall__c
            WHERE Recall_Number__c IN ('Z-2001-2026', 'D-3001-2026')
        ]) {
            recallsByNumber.put(r.Recall_Number__c, r);
        }

        System.assertEquals(2, recallsByNumber.size(), 'Both device and drug recalls should be present');
        System.assertEquals(
            'Serials SN-1000 through SN-1250; excludes SN-1111',
            recallsByNumber.get('Z-2001-2026').Code_Info__c,
            'Full Code_Info__c should be preserved without truncation'
        );
    }
}