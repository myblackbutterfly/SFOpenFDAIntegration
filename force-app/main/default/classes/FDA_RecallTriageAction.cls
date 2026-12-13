public with sharing class FDA_RecallTriageAction {

    @TestVisible
    private static final String DEFAULT_NAMED_CREDENTIAL_ENDPOINT = 'callout:FDA_Triage_Service/triage';

    @TestVisible
    private static String testEndpointOverride;

    @TestVisible
    private static String testServiceKeyOverride;

    @TestVisible
    private static List<Map<String, Object>> testDefaultInventoryOverride;



    public class Request {
        @InvocableVariable(label='Recall Record ID' description='ID of the FDA_Recall__c record to triage' required=true)
        public Id recallId;

        @InvocableVariable(label='Inventory JSON' description='Optional JSON array of inventory items to match against' required=false)
        public String inventoryJson;

        @InvocableVariable(label='Endpoint URL Override' description='Optional override URL for /triage endpoint' required=false)
        public String endpointUrlOverride;
    }

    public class Response {
        @InvocableVariable(label='Recall Record ID')
        public Id recallId;

        @InvocableVariable(label='Overall Severity')
        public String overallSeverity;

        @InvocableVariable(label='Clinical Summary')
        public String clinicalSummary;

        @InvocableVariable(label='Confidence Score')
        public Decimal confidenceScore;

        @InvocableVariable(label='Requires Human Review')
        public Boolean requiresHumanReview;

        @InvocableVariable(label='Is Success')
        public Boolean isSuccess;

        @InvocableVariable(label='Message')
        public String message;
    }

    public class BatchRequest {
        @InvocableVariable(label='Batch Limit' description='Max unchecked recalls to triage (default 10)' required=false)
        public Integer batchLimit;
    }

    @InvocableMethod(label='Triage Unchecked FDA Recalls Batch'
                     description='Queries FDA_Recall__c where Alert_Checked__c = false and runs AI triage callouts')
    public static List<Response> triageUncheckedBatch(List<BatchRequest> requests) {
        Integer maxBatch = 10;
        if (requests != null && !requests.isEmpty() && requests[0] != null && requests[0].batchLimit != null && requests[0].batchLimit > 0) {
            maxBatch = Math.min(requests[0].batchLimit, 50);
        }

        List<FDA_Recall__c> unchecked = [
            SELECT Id
            FROM FDA_Recall__c
            WHERE Alert_Checked__c = false
            ORDER BY CreatedDate DESC
            LIMIT :maxBatch
        ];

        List<Request> reqs = new List<Request>();
        for (FDA_Recall__c rec : unchecked) {
            Request r = new Request();
            r.recallId = rec.Id;
            reqs.add(r);
        }

        if (reqs.isEmpty()) {
            return new List<Response>();
        }
        return triageRecalls(reqs);
    }

    public static List<Response> triageRecalls(List<Request> requests) {
        List<Response> responses = new List<Response>();
        if (requests == null || requests.isEmpty()) {
            return responses;
        }

        Set<Id> recallIds = new Set<Id>();
        Boolean needsDefaultInventory = false;
        for (Request req : requests) {
            if (req != null) {
                if (req.recallId != null) {
                    recallIds.add(req.recallId);
                }
                if (String.isBlank(req.inventoryJson)) {
                    needsDefaultInventory = true;
                }
            }
        }

        Map<Id, FDA_Recall__c> recallsById = new Map<Id, FDA_Recall__c>([
            SELECT Id, Name, Recall_Number__c, Classification__c, Product_Description__c,
                   Reason_for_Recall__c, Code_Info__c, Distribution_Pattern__c,
                   Product_Type__c, Recalling_Firm__c, Status__c,
                   AI_Severity__c, AI_Clinical_Summary__c, AI_Confidence_Score__c,
                   Requires_Human_Review__c, AI_Matched_Assets_JSON__c
            FROM FDA_Recall__c
            WHERE Id IN :recallIds
        ]);

        List<Map<String, Object>> defaultInventoryList = needsDefaultInventory
            ? loadDefaultAssetInventory()
            : null;

        String defaultEndpoint = resolveEndpointUrl();
        String serviceKey = resolveServiceKey();
        List<FDA_Recall__c> recordsToUpdate = new List<FDA_Recall__c>();

        for (Request req : requests) {
            Response res = new Response();
            res.recallId = (req != null) ? req.recallId : null;
            res.isSuccess = false;
            res.requiresHumanReview = false;

            if (req == null || req.recallId == null || !recallsById.containsKey(req.recallId)) {
                res.message = 'FDA_Recall__c record not found for ID: ' + String.valueOf(res.recallId);
                responses.add(res);
                continue;
            }

            FDA_Recall__c rec = recallsById.get(req.recallId);
            String targetUrl = String.isNotBlank(req.endpointUrlOverride) ? req.endpointUrlOverride : defaultEndpoint;

            if (String.isBlank(targetUrl)) {
                res.message = 'No triage endpoint URL configured.';
                responses.add(res);
                continue;
            }

            try {
                Map<String, Object> recallPayload = new Map<String, Object>{
                    'recall_number' => rec.Recall_Number__c,
                    'classification' => rec.Classification__c,
                    'product_description' => rec.Product_Description__c,
                    'reason_for_recall' => rec.Reason_for_Recall__c,
                    'code_info' => rec.Code_Info__c,
                    'distribution_pattern' => rec.Distribution_Pattern__c,
                    'product_type' => rec.Product_Type__c,
                    'recalling_firm' => rec.Recalling_Firm__c,
                    'status' => rec.Status__c
                };

                Map<String, Object> bodyMap = new Map<String, Object>{
                    'recall_payload' => recallPayload
                };

                if (String.isNotBlank(req.inventoryJson)) {
                    bodyMap.put('inventory_list', JSON.deserializeUntyped(req.inventoryJson));
                } else if (defaultInventoryList != null && !defaultInventoryList.isEmpty()) {
                    bodyMap.put('inventory_list', defaultInventoryList);
                }

                HttpRequest httpReq = new HttpRequest();
                httpReq.setEndpoint(targetUrl);
                httpReq.setMethod('POST');
                httpReq.setTimeout(60000);
                httpReq.setHeader('Content-Type', 'application/json');
                if (String.isNotBlank(serviceKey)) {
                    httpReq.setHeader('X-Service-Key', serviceKey);
                }
                httpReq.setBody(JSON.serialize(bodyMap));

                Http httpClient = new Http();
                HttpResponse httpRes = httpClient.send(httpReq);

                if (httpRes.getStatusCode() < 200 || httpRes.getStatusCode() >= 300) {
                    res.message = 'Triage service HTTP ' + httpRes.getStatusCode() + ': ' + httpRes.getBody();
                    responses.add(res);
                    continue;
                }

                Map<String, Object> parsed = (Map<String, Object>) JSON.deserializeUntyped(httpRes.getBody());
                String severity = parsed.get('overall_severity') != null ? String.valueOf(parsed.get('overall_severity')) : null;
                String summary = parsed.get('clinical_summary') != null ? String.valueOf(parsed.get('clinical_summary')) : null;
                Boolean needsReview = parsed.get('requires_human_review') != null ? Boolean.valueOf(parsed.get('requires_human_review')) : false;

                Decimal score = null;
                if (parsed.get('confidence_score') != null) {
                    score = Decimal.valueOf(String.valueOf(parsed.get('confidence_score')));
                }

                String matchedAssetsJson = null;
                if (parsed.get('matched_assets') != null) {
                    matchedAssetsJson = JSON.serialize(parsed.get('matched_assets'));
                }

                rec.AI_Severity__c = severity;
                rec.AI_Clinical_Summary__c = summary;
                rec.AI_Confidence_Score__c = score;
                rec.Requires_Human_Review__c = needsReview;
                rec.AI_Matched_Assets_JSON__c = matchedAssetsJson;
                recordsToUpdate.add(rec);

                res.overallSeverity = severity;
                res.clinicalSummary = summary;
                res.confidenceScore = score;
                res.requiresHumanReview = needsReview;
                res.isSuccess = true;
                res.message = 'Triage completed successfully.';
            } catch (Exception ex) {
                res.message = 'Triage error: ' + ex.getMessage();
            }

            responses.add(res);
        }

        if (!recordsToUpdate.isEmpty()) {
            update recordsToUpdate;
        }

        return responses;
    }

    @TestVisible
    private static List<Map<String, Object>> loadDefaultAssetInventory() {
        if (Test.isRunningTest() && testDefaultInventoryOverride != null) {
            return testDefaultInventoryOverride;
        }

        List<Map<String, Object>> items = new List<Map<String, Object>>();
        List<Asset> assets = [
            SELECT Id, Name, SerialNumber, Quantity, Status, Description,
                   StockKeepingUnit, ProductCode, Product2Id,
                   Product2.Name, Product2.ProductCode, Product2.Description,
                   Product2.Family, Product2.StockKeepingUnit
            FROM Asset
            WHERE IsDeleted = false
            LIMIT 500
        ];

        for (Asset a : assets) {
            items.add(new Map<String, Object>{
                'asset_id' => a.Id,
                'asset_name' => a.Name,
                'lot_or_serial' => a.SerialNumber,
                'serial_number' => a.SerialNumber,
                'quantity' => a.Quantity,
                'status' => a.Status,
                'asset_description' => a.Description,
                'asset_sku' => a.StockKeepingUnit,
                'product_id' => a.Product2Id,
                'product_name' => (a.Product2 != null) ? a.Product2.Name : null,
                'product_code' => String.isNotBlank(a.ProductCode)
                    ? a.ProductCode
                    : ((a.Product2 != null) ? a.Product2.ProductCode : null),
                'product_sku' => (a.Product2 != null) ? a.Product2.StockKeepingUnit : null,
                'product_family' => (a.Product2 != null) ? a.Product2.Family : null,
                'product_description' => (a.Product2 != null) ? a.Product2.Description : null
            });
        }

        return items;
    }

    private static String resolveEndpointUrl() {
        if (Test.isRunningTest() && String.isNotBlank(testEndpointOverride)) {
            return testEndpointOverride;
        }
        return DEFAULT_NAMED_CREDENTIAL_ENDPOINT;
    }

    private static String resolveServiceKey() {
        if (Test.isRunningTest() && String.isNotBlank(testServiceKeyOverride)) {
            return testServiceKeyOverride;
        }
        return '';
    }
}