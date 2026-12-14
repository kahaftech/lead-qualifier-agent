public with sharing class KahafLeadQualifierQueueable implements Queueable {
    private List<Id> leadIds;

    public KahafLeadQualifierQueueable(List<Id> leadIds) {
        this.leadIds = leadIds == null ? new List<Id>() : leadIds;
    }

    public void execute(QueueableContext context) {
        for (Id leadId : leadIds) {
            try {
                KahafLeadQualifierService.scoreLead(leadId);
            } catch (Exception e) {
                Lead err = new Lead(Id = leadId, Kahaf_Agent_Status__c = 'Error');
                try {
                    err.Kahaf_Score_Rationale__c = e.getMessage();
                    update err;
                } catch (Exception ignore) {
                }
            }
        }
    }
}
