public with sharing class FDA_RecallAlertAction {

    public class Request {
        @InvocableVariable(label='Batch Limit' description='Max unchecked records to evaluate per run (default 20)' required=false)
        public Integer batchLimit;

        @InvocableVariable(label='Create Cases' description='Create Case records for actionable recalls (default true)' required=false)
        public Boolean createCases;

        @InvocableVariable(label='Assigned Owner Id' description='User or Queue Id to assign created Cases to (defaults to running user)' required=false)
        public Id ownerId;

        @InvocableVariable(label='Notification Recipient Email' description='Target email returned in Response for Flow routing (defaults to running user email)' required=false)
        public String recipientEmail;
    }

    public class Response {
        @InvocableVariable(label='Fault Error message' description='Exception message and stack trace')
        public String errorMessage;

        @InvocableVariable(label='Actionable Item Notification Text' description='Concatenated text containing all actionable recall details')
        public String notification;

        @InvocableVariable(label='Cases Created' description='Number of Case records created')
        public Integer casesCreated;

        @InvocableVariable(label='Assigned Owner Id' description='Resolved Owner Id applied to created Cases')
        public Id assignedOwnerId;

        @InvocableVariable(label='Resolved Recipient Email' description='Resolved recipient email for downstream Flow Send Email action')
        public String resolvedRecipientEmail;
    }

    @InvocableMethod(label='Evaluate AI Triage, Create Cases & Mark Checked'
                     description='Evaluates FDA_Recall__c where Alert_Checked__c = false using AI fields, assigns and creates Cases for actionable items, and marks Alert_Checked__c = true')
    public static List<Response> getActionableRecallText(List<Request> requests) {
        Response res = new Response();
        res.errorMessage = '';
        res.notification = '';
        res.casesCreated = 0;
        res.assignedOwnerId = UserInfo.getUserId();
        res.resolvedRecipientEmail = UserInfo.getUserEmail();

        Integer maxBatch = 20;
        Boolean shouldCreateCases = true;

        try {
            if (requests != null && !requests.isEmpty() && requests[0] != null) {
                Request req = requests[0];
                if (req.batchLimit != null && req.batchLimit > 0) {
                    maxBatch = Math.min(req.batchLimit, 100);
                }
                if (req.createCases != null) {
                    shouldCreateCases = req.createCases;
                }
                if (req.ownerId != null) {
                    res.assignedOwnerId = req.ownerId;
                }
                if (String.isNotBlank(req.recipientEmail)) {
                    res.resolvedRecipientEmail = req.recipientEmail.trim();
                }
            }

            List<FDA_Recall__c> uncheckedRecalls = [
                SELECT Id, Name, Recall_Number__c, Recalling_Firm__c, Product_Description__c,
                       Reason_for_Recall__c, Code_Info__c, Alert_Checked__c,
                       AI_Severity__c, AI_Confidence_Score__c, AI_Clinical_Summary__c,
                       Requires_Human_Review__c, AI_Matched_Assets_JSON__c
                FROM FDA_Recall__c
                WHERE Alert_Checked__c = false
                ORDER BY CreatedDate DESC
                LIMIT :maxBatch
            ];

            List<FDA_Recall__c> actionableRecalls = new List<FDA_Recall__c>();
            List<FDA_Recall__c> recordsToUpdate = new List<FDA_Recall__c>();
            List<Case> casesToInsert = new List<Case>();
            List<FDA_Recall__c> caseSourceRecalls = new List<FDA_Recall__c>();

            for (FDA_Recall__c rec : uncheckedRecalls) {
                String matchedJson = (rec.AI_Matched_Assets_JSON__c == null) ? '' : rec.AI_Matched_Assets_JSON__c.trim();
                Boolean hasMatchedAssets = String.isNotBlank(matchedJson) &&
                    matchedJson != '[]' &&
                    matchedJson != 'null';

                Boolean isActionable =
                    hasMatchedAssets ||
                    rec.AI_Severity__c == 'CRITICAL_IMMEDIATE' ||
                    rec.AI_Severity__c == 'HIGH_PRIORITY' ||
                    rec.Requires_Human_Review__c == true;

                if (isActionable && shouldCreateCases) {
                    actionableRecalls.add(rec);

                    Case c = new Case();
                    String sevLabel = String.isNotBlank(rec.AI_Severity__c) ? rec.AI_Severity__c : 'ASSET_MATCH';
                    c.OwnerId = res.assignedOwnerId;
                    c.Subject = 'Recall Triage [' + sevLabel + ']: ' + rec.Recall_Number__c;
                    c.Priority = (rec.AI_Severity__c == 'CRITICAL_IMMEDIATE' || hasMatchedAssets) ? 'High' : 'Medium';
                    c.Status = 'New';
                    c.Description =
                        'Recall Number: ' + rec.Recall_Number__c + '\n' +
                        'Firm: ' + rec.Recalling_Firm__c + '\n' +
                        'AI Severity: ' + rec.AI_Severity__c + '\n' +
                        'Confidence Score: ' + String.valueOf(rec.AI_Confidence_Score__c) + '\n' +
                        'Requires Human Review: ' + String.valueOf(rec.Requires_Human_Review__c) + '\n\n' +
                        'Clinical Summary:\n' + rec.AI_Clinical_Summary__c + '\n\n' +
                        'Matched Assets JSON:\n' + rec.AI_Matched_Assets_JSON__c;
                    casesToInsert.add(c);
                    caseSourceRecalls.add(rec);
                } else {
                    rec.Alert_Checked__c = true;
                    recordsToUpdate.add(rec);
                }
            }

            if (!casesToInsert.isEmpty()) {
                Database.DMLOptions dmlOpts = new Database.DMLOptions();
                dmlOpts.EmailHeader.triggerUserEmail = true;
                Database.insert(casesToInsert, dmlOpts);

                res.casesCreated = casesToInsert.size();

                for (Integer i = 0; i < casesToInsert.size(); i++) {
                    if (casesToInsert[i].Id != null) {
                        FDA_Recall__c handledRec = caseSourceRecalls[i];
                        handledRec.Alert_Checked__c = true;
                        recordsToUpdate.add(handledRec);
                    }
                }
            }

            if (!recordsToUpdate.isEmpty()) {
                update recordsToUpdate;
            }

            if (actionableRecalls.isEmpty()) {
                res.notification = 'No new actionable recalls found.';
            } else {
                res.notification = 'Actionable Recall Alerts (' + actionableRecalls.size() + ' flagged, ' + res.casesCreated + ' Case(s) created, Owner: ' + res.assignedOwnerId + '):\n\n';
                for (FDA_Recall__c rec : actionableRecalls) {
                    res.notification += '• Recall Number: ' + rec.Recall_Number__c + '\n';
                    res.notification += '  Severity: ' + rec.AI_Severity__c + ' | Human Review: ' + String.valueOf(rec.Requires_Human_Review__c) + '\n';
                    res.notification += '  Firm: ' + rec.Recalling_Firm__c + '\n';
                    res.notification += '  Summary: ' + rec.AI_Clinical_Summary__c + '\n';
                    res.notification += '  Code Info: ' + rec.Code_Info__c + '\n\n';
                }
            }
        } catch (Exception ex) {
            System.debug(LoggingLevel.ERROR, 'Stack Trace: ' + ex.getStackTraceString());
            res.errorMessage = ex.getMessage() + '\n' + ex.getStackTraceString();
        }

        return new List<Response>{ res };
    }
}