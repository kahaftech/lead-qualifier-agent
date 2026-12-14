@IsTest
private class KahafAgentConfigTest {
    @IsTest
    static void defaultsWhenMissing() {
        System.assertEquals(true, KahafAgentConfig.isActive('Does_Not_Exist'));
        System.assertEquals(false, KahafAgentConfig.autoApply('Does_Not_Exist'));
        System.assertEquals('fallback', KahafAgentConfig.systemPrompt('Does_Not_Exist', 'fallback'));
    }
}
