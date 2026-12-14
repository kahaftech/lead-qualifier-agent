/**
 * Lead Qualifier agent — scores Sales Cloud Leads, writes rationale, creates AE review Task.
 * Human-in-the-loop: never sends outbound email.
 */
public with sharing class KahafLeadQualifierService {
    public static final String AGENT_KEY = 'Lead_Qualifier';

    public class Result {
        public Id leadId;
        public Integer score;
        public String rating;
        public String rationale;
        public Id taskId;
        public String status;
        public String message;
    }

    public static Result scoreLead(Id leadId) {
        Result out = new Result();
        out.leadId = leadId;

        if (!KahafAgentConfig.isActive(AGENT_KEY)) {
            out.status = 'Skipped';
            out.message = 'Agent inactive';
            return out;
        }

        Lead leadRow = [
            SELECT Id, FirstName, LastName, Company, Title, Email, Industry, LeadSource,
                   NumberOfEmployees, Description, Rating, Kahaf_Lead_Score__c,
                   Kahaf_Score_Rationale__c, Kahaf_Agent_Status__c
            FROM Lead
            WHERE Id = :leadId
            LIMIT 1
        ];

        HeuristicScore heuristic = scoreHeuristic(leadRow);

        KahafLlmClient.Request req = new KahafLlmClient.Request();
        req.systemPrompt = KahafAgentConfig.systemPrompt(
            AGENT_KEY,
            'Score Salesforce leads. Return JSON: score, rating, rationale.'
        );
        req.userPrompt = buildPrompt(leadRow, heuristic);

        KahafLlmClient.Response llm = KahafLlmClient.complete(AGENT_KEY, req);
        ParsedScore parsed = parseLlmOrHeuristic(llm, heuristic);

        leadRow.Kahaf_Lead_Score__c = parsed.score;
        leadRow.Kahaf_Score_Rationale__c = parsed.rationale;
        leadRow.Kahaf_Agent_Status__c = 'Scored';
        if (KahafAgentConfig.autoApply(AGENT_KEY) || String.isBlank(leadRow.Rating)) {
            leadRow.Rating = parsed.rating;
        }
        if (String.isBlank(leadRow.Description)) {
            leadRow.Description = 'Kahaf Lead Qualifier: ' + parsed.rationale;
        } else if (!leadRow.Description.contains('Kahaf Lead Qualifier:')) {
            leadRow.Description = leadRow.Description + '\n\nKahaf Lead Qualifier: ' + parsed.rationale;
        }

        update leadRow;

        Task review = new Task(
            Subject = 'Review AI-scored lead (' + parsed.rating + ' / ' + parsed.score + ')',
            WhoId = leadRow.Id,
            Status = 'Not Started',
            Priority = parsed.score >= 70 ? 'High' : 'Normal',
            ActivityDate = Date.today().addDays(1),
            Description = parsed.rationale +
                '\n\nHuman review required before any outbound email.'
        );
        insert review;

        out.score = parsed.score;
        out.rating = parsed.rating;
        out.rationale = parsed.rationale;
        out.taskId = review.Id;
        out.status = 'Scored';
        out.message = llm.ok ? 'ok' : 'scored_with_heuristic:' + llm.errorMessage;
        return out;
    }

    public static List<Result> scoreLeads(List<Id> leadIds) {
        List<Result> results = new List<Result>();
        for (Id leadId : leadIds) {
            results.add(scoreLead(leadId));
        }
        return results;
    }

    @TestVisible
    private class HeuristicScore {
        Integer score;
        String rating;
        String rationale;
    }

    @TestVisible
    private class ParsedScore {
        Integer score;
        String rating;
        String rationale;
    }

    @TestVisible
    private static HeuristicScore scoreHeuristic(Lead leadRow) {
        Integer score = 35;
        List<String> reasons = new List<String>();

        if (String.isNotBlank(leadRow.Email) && leadRow.Email.contains('@') &&
            !leadRow.Email.toLowerCase().endsWith('gmail.com') &&
            !leadRow.Email.toLowerCase().endsWith('yahoo.com')) {
            score += 20;
            reasons.add('business email domain');
        }
        if (String.isNotBlank(leadRow.Company)) {
            score += 10;
            reasons.add('company present');
        }
        if (String.isNotBlank(leadRow.Title)) {
            String t = leadRow.Title.toLowerCase();
            if (t.contains('vp') || t.contains('director') || t.contains('head') ||
                t.contains('chief') || t.contains('founder') || t.contains('owner')) {
                score += 20;
                reasons.add('senior title');
            } else {
                score += 8;
                reasons.add('title present');
            }
        }
        if (leadRow.NumberOfEmployees != null) {
            if (leadRow.NumberOfEmployees >= 200) {
                score += 15;
                reasons.add('200+ employees');
            } else if (leadRow.NumberOfEmployees >= 50) {
                score += 10;
                reasons.add('50+ employees');
            }
        }
        if (String.isNotBlank(leadRow.Industry)) {
            score += 5;
            reasons.add('industry set');
        }

        if (score > 100) score = 100;
        HeuristicScore hs = new HeuristicScore();
        hs.score = score;
        hs.rating = score >= 70 ? 'Hot' : (score >= 45 ? 'Warm' : 'Cold');
        hs.rationale = 'Heuristic: ' + String.join(reasons, ', ') + ' → ' + score;
        return hs;
    }

    private static String buildPrompt(Lead leadRow, HeuristicScore heuristic) {
        return 'Lead JSON:\n' + JSON.serialize(new Map<String, Object>{
            'name' => ((leadRow.FirstName == null ? '' : leadRow.FirstName + ' ') + leadRow.LastName),
            'company' => leadRow.Company,
            'title' => leadRow.Title,
            'email' => leadRow.Email,
            'industry' => leadRow.Industry,
            'leadSource' => leadRow.LeadSource,
            'employees' => leadRow.NumberOfEmployees,
            'description' => leadRow.Description,
            'heuristicScore' => heuristic.score,
            'heuristicRating' => heuristic.rating,
            'heuristicRationale' => heuristic.rationale
        });
    }

    @TestVisible
    private static ParsedScore parseLlmOrHeuristic(KahafLlmClient.Response llm, HeuristicScore heuristic) {
        ParsedScore parsed = new ParsedScore();
        parsed.score = heuristic.score;
        parsed.rating = heuristic.rating;
        parsed.rationale = heuristic.rationale;

        if (llm == null || !llm.ok || String.isBlank(llm.text) || llm.text.contains('"stub":true')) {
            return parsed;
        }

        try {
            String jsonText = llm.text;
            Integer start = jsonText.indexOf('{');
            Integer last = jsonText.lastIndexOf('}');
            if (start >= 0 && last > start) {
                jsonText = jsonText.substring(start, last + 1);
            }
            Map<String, Object> m = (Map<String, Object>) JSON.deserializeUntyped(jsonText);
            if (m.containsKey('score')) {
                parsed.score = Integer.valueOf(String.valueOf(m.get('score')));
            }
            if (m.containsKey('rating') && m.get('rating') != null) {
                parsed.rating = String.valueOf(m.get('rating'));
            }
            if (m.containsKey('rationale') && m.get('rationale') != null) {
                parsed.rationale = String.valueOf(m.get('rationale'));
            }
        } catch (Exception e) {
            parsed.rationale = heuristic.rationale + ' | LLM parse fallback: ' + e.getMessage();
        }
        return parsed;
    }
}
