/**
 * Thin LLM HTTP client with a deterministic Stub provider for sandbox demos.
 * Swap providers via Custom Metadata (Kahaf_Agent_Setting__mdt) + Named Credential.
 * Expandable: add Provider__c values and branch in call().
 */
public with sharing class KahafLlmClient {
    public class Request {
        public String systemPrompt;
        public String userPrompt;
        public Integer maxTokens = 800;
    }

    public class Response {
        public Boolean ok;
        public String text;
        public String provider;
        public String errorMessage;
    }

    public static Response complete(String agentKey, Request req) {
        Kahaf_Agent_Setting__mdt cfg = KahafAgentConfig.get(agentKey);
        String provider = cfg != null && String.isNotBlank(cfg.Provider__c)
            ? cfg.Provider__c
            : 'Stub';

        if (provider == 'Stub' || Test.isRunningTest()) {
            return stubComplete(req, provider);
        }
        if (provider == 'OpenAI' || provider == 'Claude') {
            return httpComplete(cfg, req, provider);
        }

        Response bad = new Response();
        bad.ok = false;
        bad.provider = provider;
        bad.errorMessage = 'Unsupported provider: ' + provider;
        return bad;
    }

    @TestVisible
    private static Response stubComplete(Request req, String provider) {
        Response res = new Response();
        res.ok = true;
        res.provider = provider == null ? 'Stub' : provider;
        // Downstream services parse JSON; stub returns a neutral envelope.
        res.text = '{"stub":true,"promptChars":' +
            String.valueOf(req == null || req.userPrompt == null ? 0 : req.userPrompt.length()) +
            '}';
        return res;
    }

    private static Response httpComplete(Kahaf_Agent_Setting__mdt cfg, Request req, String provider) {
        Response res = new Response();
        res.provider = provider;
        try {
            String namedCred = String.isNotBlank(cfg.Named_Credential__c)
                ? cfg.Named_Credential__c
                : 'Kahaf_LLM';
            HttpRequest httpReq = new HttpRequest();
            httpReq.setMethod('POST');
            httpReq.setTimeout(120000);
            httpReq.setHeader('Content-Type', 'application/json');

            if (provider == 'OpenAI') {
                httpReq.setEndpoint('callout:' + namedCred + '/v1/chat/completions');
                Map<String, Object> body = new Map<String, Object>{
                    'model' => String.isNotBlank(cfg.Model__c) ? cfg.Model__c : 'gpt-4o-mini',
                    'temperature' => 0.2,
                    'messages' => new List<Object>{
                        new Map<String, Object>{ 'role' => 'system', 'content' => req.systemPrompt },
                        new Map<String, Object>{ 'role' => 'user', 'content' => req.userPrompt }
                    }
                };
                httpReq.setBody(JSON.serialize(body));
            } else {
                // Claude Messages API via Named Credential base URL
                httpReq.setEndpoint('callout:' + namedCred + '/v1/messages');
                httpReq.setHeader('anthropic-version', '2023-06-01');
                Map<String, Object> body = new Map<String, Object>{
                    'model' => String.isNotBlank(cfg.Model__c) ? cfg.Model__c : 'claude-sonnet-4-20250514',
                    'max_tokens' => req.maxTokens,
                    'system' => req.systemPrompt,
                    'messages' => new List<Object>{
                        new Map<String, Object>{ 'role' => 'user', 'content' => req.userPrompt }
                    }
                };
                httpReq.setBody(JSON.serialize(body));
            }

            HttpResponse httpRes = new Http().send(httpReq);
            if (httpRes.getStatusCode() >= 200 && httpRes.getStatusCode() < 300) {
                res.ok = true;
                res.text = extractText(provider, httpRes.getBody());
            } else {
                res.ok = false;
                res.errorMessage = 'HTTP ' + httpRes.getStatusCode() + ': ' + httpRes.getBody();
            }
        } catch (Exception e) {
            res.ok = false;
            res.errorMessage = e.getMessage();
        }
        return res;
    }

    @TestVisible
    private static String extractText(String provider, String body) {
        Map<String, Object> parsed = (Map<String, Object>) JSON.deserializeUntyped(body);
        if (provider == 'OpenAI') {
            List<Object> choices = (List<Object>) parsed.get('choices');
            if (choices != null && !choices.isEmpty()) {
                Map<String, Object> choice = (Map<String, Object>) choices[0];
                Map<String, Object> message = (Map<String, Object>) choice.get('message');
                return (String) message.get('content');
            }
        } else {
            List<Object> content = (List<Object>) parsed.get('content');
            if (content != null && !content.isEmpty()) {
                Map<String, Object> block = (Map<String, Object>) content[0];
                return (String) block.get('text');
            }
        }
        return body;
    }
}
