public with sharing class FDA_RecallFetchAction {

    public static final String NOT_APPLICABLE = 'N/A';

    public class Request {
        @InvocableVariable(label='Record Limit' description='Max records to fetch per endpoint (defaults to 200)' required=false)
        public Integer recordLimit;

        @InvocableVariable(label='Start Date (YYYY-MM-DD)' description='Optional override start date. Defaults to 14 days ago if blank.' required=false)
        public Date startDateOverride;
    }

    public class Response {
        @InvocableVariable(label='Records Processed' description='Total number of recall records upserted')
        public Integer recordsProcessed;

        @InvocableVariable(label='Is Success' description='Full operation completed')
        public Boolean isSuccess;

        @InvocableVariable(label='Message' description='Success or error message')
        public String message;
    }

    @InvocableMethod(label='Fetch openFDA Device & Drug Recalls'
                     description='Fetches device and drug recalls using a configurable date window and upserts FDA_Recall__c'
                     category='FDA Compliance')
    public static List<Response> fetchRecalls(List<Request> requests) {
        List<Response> responses = new List<Response>();
        Response res = new Response();
        res.recordsProcessed = 0;
        res.isSuccess = false;

        Integer maxRecordCount = 200;
        Date startDate = null;

        if (requests != null && !requests.isEmpty() && requests[0] != null) {
            if (requests[0].recordLimit != null && requests[0].recordLimit > 0) {
                maxRecordCount = Math.min(requests[0].recordLimit, 1000);
            }
            if (requests[0].startDateOverride != null) {
                startDate = requests[0].startDateOverride;
            }
        }

        if (startDate == null) {
            startDate = Date.today().addDays(-14);
        }

        Date endDate = Date.today();
        String startStr = DateTime.newInstance(startDate, Time.newInstance(0, 0, 0, 0)).format('yyyyMMdd');
        String endStr = DateTime.newInstance(endDate, Time.newInstance(0, 0, 0, 0)).format('yyyyMMdd');

        // Clinical recall endpoints only (food and event-count endpoints removed)
        Map<String, String> recallEndpoints = new Map<String, String>{
            'device' => 'https://api.fda.gov/device/enforcement.json?search=report_date:[' + startStr + '+TO+' + endStr + ']&sort=report_date:desc&limit=' + maxRecordCount,
            'drug'   => 'https://api.fda.gov/drug/enforcement.json?search=recall_initiation_date:[' + startStr + '+TO+' + endStr + ']&sort=recall_initiation_date:desc&limit=' + maxRecordCount
        };

        List<FDA_Recall__c> recallsToUpsert = new List<FDA_Recall__c>();
        Set<String> seenRecallNumbers = new Set<String>();

        try {
            Http http = new Http();

            for (String domainKey : recallEndpoints.keySet()) {
                HttpRequest req = new HttpRequest();
                req.setEndpoint(recallEndpoints.get(domainKey));
                req.setMethod('GET');
                req.setTimeout(120000);

                HttpResponse httpRes = http.send(req);
                if (httpRes.getStatusCode() == 200) {
                    Map<String, Object> root = (Map<String, Object>) JSON.deserializeUntyped(httpRes.getBody());
                    List<Object> results = (List<Object>) root.get('results');

                    if (results != null) {
                        for (Object obj : results) {
                            Map<String, Object> item = (Map<String, Object>) obj;
                            String fdaNumber = getStringOrDefault(item, 'recall_number', NOT_APPLICABLE);

                            if (fdaNumber == NOT_APPLICABLE || seenRecallNumbers.contains(fdaNumber)) {
                                continue;
                            }
                            seenRecallNumbers.add(fdaNumber);

                            FDA_Recall__c rec = new FDA_Recall__c();
                            rec.Name = fdaNumber;
                            rec.Recall_Number__c = fdaNumber;
                            rec.Recalling_Firm__c = getStringOrDefault(item, 'recalling_firm', NOT_APPLICABLE);
                            rec.Product_Description__c = getStringOrDefault(item, 'product_description', NOT_APPLICABLE);
                            rec.Reason_for_Recall__c = getStringOrDefault(item, 'reason_for_recall', NOT_APPLICABLE);
                            rec.Classification__c = getStringOrDefault(item, 'classification', NOT_APPLICABLE);
                            rec.Status__c = getStringOrDefault(item, 'status', NOT_APPLICABLE);
                            rec.Distribution_Pattern__c = getStringOrDefault(item, 'distribution_pattern', NOT_APPLICABLE);
                            rec.Product_Quantity__c = getStringOrDefault(item, 'product_quantity', NOT_APPLICABLE);
                            rec.Product_Type__c = getStringOrDefault(item, 'product_type', NOT_APPLICABLE);
                            rec.Voluntary_Mandated__c = getStringOrDefault(item, 'voluntary_mandated', NOT_APPLICABLE);
                            rec.Initial_Firm_Notification__c = getStringOrDefault(item, 'initial_firm_notification', NOT_APPLICABLE);
                            rec.City__c = getStringOrDefault(item, 'city', NOT_APPLICABLE);
                            rec.State__c = getStringOrDefault(item, 'state', NOT_APPLICABLE);
                            rec.Country__c = getStringOrDefault(item, 'country', NOT_APPLICABLE);
                            rec.Postal_Code__c = getStringOrDefault(item, 'postal_code', NOT_APPLICABLE);
                            rec.Event_ID__c = getStringOrDefault(item, 'event_id', NOT_APPLICABLE);
                            rec.Report_Date__c = parseFDADate(getStringOrDefault(item, 'report_date', null));

                            String initDateStr = (domainKey == 'device')
                                ? getStringOrDefault(item, 'report_date', null)
                                : getStringOrDefault(item, 'recall_initiation_date', null);
                            rec.Initiation_Date__c = parseFDADate(initDateStr);
                            rec.Center_Classification_Date__c = parseFDADate(getStringOrDefault(item, 'center_classification_date', null));
                            rec.Termination_Date__c = parseFDADate(getStringOrDefault(item, 'termination_date', null));

                            // Keep full Code_Info__c so lot/serial ranges and exclusions are intact for AI triage
                            rec.Code_Info__c = getStringOrDefault(item, 'code_info', NOT_APPLICABLE);
                            recallsToUpsert.add(rec);
                        }
                    }
                } else if (httpRes.getStatusCode() != 404) {
                    res.message = 'OpenFDA Recall API Error (' + domainKey + '): HTTP ' + httpRes.getStatusCode();
                    responses.add(res);
                    return responses;
                }
            }

            if (!recallsToUpsert.isEmpty()) {
                Database.UpsertResult[] recallResults = Database.upsert(recallsToUpsert, FDA_Recall__c.Fields.Recall_Number__c, false);
                for (Database.UpsertResult sr : recallResults) {
                    if (sr.isSuccess()) {
                        res.recordsProcessed++;
                    }
                }
            }

            res.isSuccess = true;
            res.message = 'Successfully synced ' + res.recordsProcessed + ' device/drug recall records.';
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'EXCEPTION: ' + e.getMessage() + ' | StackTrace: ' + e.getStackTraceString());
            res.isSuccess = false;
            res.recordsProcessed = 0;
            res.message = 'Exception during sync: ' + e.getMessage();
        }

        responses.add(res);
        return responses;
    }

    public static String getStringOrDefault(Map<String, Object> itemMap, String key, String defaultValue) {
        if (itemMap != null && itemMap.containsKey(key) && itemMap.get(key) != null) {
            String val = String.valueOf(itemMap.get(key)).trim();
            if (String.isNotBlank(val)) {
                return val;
            }
        }
        return defaultValue;
    }

    public static Date parseFDADate(String dateStr) {
        if (String.isBlank(dateStr) || dateStr.length() != 8) {
            return null;
        }
        try {
            return Date.newInstance(
                Integer.valueOf(dateStr.substring(0, 4)),
                Integer.valueOf(dateStr.substring(4, 6)),
                Integer.valueOf(dateStr.substring(6, 8))
            );
        } catch (Exception e) {
            return null;
        }
    }
}