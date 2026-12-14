@IsTest
private class KahafLeadQualifierServiceTest {
    @IsTest
    static void scoresLeadAndCreatesTask() {
        Lead l = new Lead(
            FirstName = 'Ada',
            LastName = 'Lovelace',
            Company = 'Analytical Engines',
            Title = 'VP Sales',
            Email = 'ada@analyticalengines.example',
            Industry = 'Technology',
            NumberOfEmployees = 120
        );
        insert l;

        Test.startTest();
        KahafLeadQualifierService.Result res = KahafLeadQualifierService.scoreLead(l.Id);
        Test.stopTest();

        System.assertEquals('Scored', res.status);
        System.assertNotEquals(null, res.score);
        System.assert(res.score >= 45);
        System.assertNotEquals(null, res.taskId);

        Lead updated = [
            SELECT Kahaf_Lead_Score__c, Kahaf_Agent_Status__c, Rating, Kahaf_Score_Rationale__c
            FROM Lead WHERE Id = :l.Id
        ];
        System.assertEquals('Scored', updated.Kahaf_Agent_Status__c);
        System.assertEquals(res.score, Integer.valueOf(updated.Kahaf_Lead_Score__c));
        System.assert(String.isNotBlank(updated.Kahaf_Score_Rationale__c));
    }

    @IsTest
    static void invocableQueues() {
        Lead l = new Lead(LastName = 'Test', Company = 'Co', Email = 'a@co.example');
        insert l;
        KahafLeadQualifierInvocable.Input inputRow = new KahafLeadQualifierInvocable.Input();
        inputRow.leadId = l.Id;
        Test.startTest();
        List<KahafLeadQualifierInvocable.Output> outs =
            KahafLeadQualifierInvocable.run(new List<KahafLeadQualifierInvocable.Input>{ inputRow });
        Test.stopTest();
        System.assertEquals(true, outs[0].queued);
    }
}
