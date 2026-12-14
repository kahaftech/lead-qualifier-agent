/**
 * Loads per-agent settings from Custom Metadata.
 * Create records in Setup → Custom Metadata Types → Kahaf Agent Setting.
 */
public with sharing class KahafAgentConfig {
    public static Kahaf_Agent_Setting__mdt get(String developerName) {
        if (String.isBlank(developerName)) {
            return null;
        }
        List<Kahaf_Agent_Setting__mdt> rows = [
            SELECT DeveloperName, MasterLabel, Provider__c, Model__c, Named_Credential__c,
                   Auto_Apply__c, System_Prompt__c, Is_Active__c
            FROM Kahaf_Agent_Setting__mdt
            WHERE DeveloperName = :developerName
            LIMIT 1
        ];
        return rows.isEmpty() ? null : rows[0];
    }

    public static Boolean isActive(String developerName) {
        Kahaf_Agent_Setting__mdt cfg = get(developerName);
        return cfg == null ? true : cfg.Is_Active__c;
    }

    public static Boolean autoApply(String developerName) {
        Kahaf_Agent_Setting__mdt cfg = get(developerName);
        return cfg != null && cfg.Auto_Apply__c;
    }

    public static String systemPrompt(String developerName, String fallback) {
        Kahaf_Agent_Setting__mdt cfg = get(developerName);
        if (cfg != null && String.isNotBlank(cfg.System_Prompt__c)) {
            return cfg.System_Prompt__c;
        }
        return fallback;
    }
}
