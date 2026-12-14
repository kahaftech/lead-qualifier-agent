/**
 * Flow / Agentforce entrypoint. Enqueues async scoring so Flow transactions stay light.
 */
public with sharing class KahafLeadQualifierInvocable {
    public class Input {
        @InvocableVariable(required=true label='Lead Id')
        public Id leadId;
    }

    public class Output {
        @InvocableVariable(label='Queued')
        public Boolean queued;
        @InvocableVariable(label='Message')
        public String message;
    }

    @InvocableMethod(
        label='Kahaf: Score Lead (Lead Qualifier)'
        description='Queues the Kahaf Lead Qualifier agent for one or more Leads.'
        category='Kahaf Tech'
    )
    public static List<Output> run(List<Input> inputs) {
        List<Id> ids = new List<Id>();
        for (Input inputRow : inputs) {
            if (inputRow != null && inputRow.leadId != null) {
                ids.add(inputRow.leadId);
            }
        }
        if (!ids.isEmpty()) {
            System.enqueueJob(new KahafLeadQualifierQueueable(ids));
        }
        List<Output> outs = new List<Output>();
        for (Integer i = 0; i < inputs.size(); i++) {
            Output o = new Output();
            o.queued = !ids.isEmpty();
            o.message = o.queued ? 'Queued Lead Qualifier' : 'No Lead Id';
            outs.add(o);
        }
        return outs;
    }
}
