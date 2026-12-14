@IsTest
private class KahafLlmClientTest {
    @IsTest
    static void stubCompletes() {
        KahafLlmClient.Request req = new KahafLlmClient.Request();
        req.systemPrompt = 'sys';
        req.userPrompt = 'hello';
        KahafLlmClient.Response res = KahafLlmClient.complete('Lead_Qualifier', req);
        System.assertEquals(true, res.ok);
        System.assert(res.text.contains('stub'));
    }
}
