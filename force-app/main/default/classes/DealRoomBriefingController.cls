public with sharing class DealRoomBriefingController {

    @AuraEnabled(cacheable=false)
    public static DealRoomBriefingResult getBriefing(Id opportunityId) {
        if (opportunityId == null) {
            throw new AuraHandledException('Opportunity ID is required.');
        }

        Opportunity opp = [
            SELECT Id, Name, StageName, Amount, CloseDate, CreatedDate,
                   OwnerId, Owner.Name, Account.Name, NextStep, Description,
                   Deal_Briefing__c
            FROM Opportunity
            WHERE Id = :opportunityId
            LIMIT 1
        ];

        if (String.isNotBlank(opp.Deal_Briefing__c)) {
            DealRoomBriefingResult cached = DealRoomBriefingResult.parse(opp.Deal_Briefing__c);
            if (cached != null && String.isNotBlank(cached.narrative)
                && cached.narrative != 'Deal briefing is temporarily unavailable.') {
                return cached;
            }
        }

        return generateAndSave(opp);
    }

    @AuraEnabled(cacheable=false)
    public static DealRoomBriefingResult regenerateBriefing(Id opportunityId) {
        if (opportunityId == null) {
            throw new AuraHandledException('Opportunity ID is required.');
        }

        Opportunity opp = [
            SELECT Id, Name, StageName, Amount, CloseDate, CreatedDate,
                   OwnerId, Owner.Name, Account.Name, NextStep, Description,
                   Deal_Briefing__c
            FROM Opportunity
            WHERE Id = :opportunityId
            LIMIT 1
        ];

        return generateAndSave(opp);
    }

    private static DealRoomBriefingResult generateAndSave(Opportunity opp) {
        try {
            String activityData = gatherActivityData(opp);
            String rawJson = callModelsAPI(buildPrompt(opp, activityData));

            if (String.isBlank(rawJson)) {
                return DealRoomBriefingResult.fallback();
            }

            String cleanJson = cleanOutput(rawJson);
            DealRoomBriefingResult result = DealRoomBriefingResult.parse(cleanJson);

            if (result.dealStats == null) {
                result.dealStats = new DealRoomBriefingResult.DealStats();
            }
            result.dealStats.accountName = opp.Account?.Name;
            result.dealStats.stageName = opp.StageName;
            result.dealStats.dealValue = opp.Amount;
            result.dealStats.closeDate = opp.CloseDate != null
                ? opp.CloseDate.format() : '';

            if (opp.CreatedDate != null && opp.CloseDate != null) {
                result.dealStats.daysToClose =
                    opp.CreatedDate.date().daysBetween(opp.CloseDate);
            }

            result.generatedDate = Datetime.now().format('MMMM d, yyyy \'at\' h:mm a');

            String jsonToSave = JSON.serialize(result);
            Opportunity toUpdate = new Opportunity(
                Id = opp.Id,
                Deal_Briefing__c = jsonToSave
            );
            update toUpdate;

            return result;
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'DealRoomBriefingController error: ' + e.getMessage());
            System.debug(LoggingLevel.ERROR, 'Stack: ' + e.getStackTraceString());
            throw new AuraHandledException('Error generating deal briefing: ' + e.getMessage());
        }
    }

    private static String gatherActivityData(Opportunity opp) {
        Id oppId = opp.Id;
        List<String> parts = new List<String>();

        List<Event> events = [
            SELECT Subject, Description, ActivityDateTime, DurationInMinutes, Who.Name
            FROM Event
            WHERE WhatId = :oppId
            ORDER BY ActivityDateTime ASC
            LIMIT 50
        ];

        List<Task> tasks = [
            SELECT Subject, Description, ActivityDate, Status, Who.Name
            FROM Task
            WHERE WhatId = :oppId
            ORDER BY ActivityDate ASC
            LIMIT 50
        ];

        List<EmailMessage> emails = [
            SELECT Subject, TextBody, FromName, ToAddress, MessageDate, Incoming
            FROM EmailMessage
            WHERE RelatedToId = :oppId
            ORDER BY MessageDate ASC
            LIMIT 50
        ];

        List<OpportunityContactRole> roles = [
            SELECT Contact.Name, Contact.Title, Role, IsPrimary
            FROM OpportunityContactRole
            WHERE OpportunityId = :oppId
        ];

        if (!roles.isEmpty()) {
            parts.add('KEY CONTACTS:');
            for (OpportunityContactRole ocr : roles) {
                String line = '- ' + ocr.Contact.Name;
                if (ocr.Contact.Title != null) line += ', ' + ocr.Contact.Title;
                if (ocr.Role != null) line += ' (' + ocr.Role + ')';
                if (ocr.IsPrimary) line += ' [PRIMARY]';
                parts.add(line);
            }
            parts.add('');
        }

        if (!events.isEmpty()) {
            parts.add('MEETINGS/EVENTS (' + events.size() + '):');
            for (Event ev : events) {
                String line = '- ';
                if (ev.ActivityDateTime != null) {
                    line += '[' + ev.ActivityDateTime.format('yyyy-MM-dd') + '] ';
                }
                line += ev.Subject;
                if (ev.Who?.Name != null) line += ' (with ' + ev.Who.Name + ')';
                if (ev.DurationInMinutes != null) line += ' [' + ev.DurationInMinutes + ' min]';
                parts.add(line);
                if (String.isNotBlank(ev.Description)) {
                    String descText = ev.Description.length() > 400
                        ? ev.Description.substring(0, 400) + '...'
                        : ev.Description;
                    parts.add('  Notes: ' + descText);
                }
            }
            parts.add('');
        }

        if (!tasks.isEmpty()) {
            parts.add('TASKS (' + tasks.size() + '):');
            for (Task t : tasks) {
                String line = '- ';
                if (t.ActivityDate != null) {
                    line += '[' + String.valueOf(t.ActivityDate) + '] ';
                }
                line += t.Subject;
                if (t.Who?.Name != null) line += ' (with ' + t.Who.Name + ')';
                line += ' [' + t.Status + ']';
                parts.add(line);
                if (String.isNotBlank(t.Description)) {
                    String descText = t.Description.length() > 400
                        ? t.Description.substring(0, 400) + '...'
                        : t.Description;
                    parts.add('  Notes: ' + descText);
                }
            }
            parts.add('');
        }

        if (!emails.isEmpty()) {
            parts.add('EMAILS (' + emails.size() + '):');
            for (EmailMessage em : emails) {
                String dir = em.Incoming ? 'INBOUND' : 'OUTBOUND';
                String line = '- [' + dir + ']';
                if (em.MessageDate != null) {
                    line += ' [' + em.MessageDate.format('yyyy-MM-dd') + ']';
                }
                line += ' ' + (em.Subject != null ? em.Subject : '(no subject)');
                if (em.FromName != null) line += ' from ' + em.FromName;
                parts.add(line);
                if (String.isNotBlank(em.TextBody)) {
                    String body = em.TextBody.length() > 500
                        ? em.TextBody.substring(0, 500) + '...'
                        : em.TextBody;
                    parts.add('  Body: ' + body);
                }
            }
            parts.add('');
        }

        Integer totalTouchpoints = events.size() + tasks.size() + emails.size();
        parts.add(0, 'TOTAL TOUCHPOINTS: ' + totalTouchpoints);
        parts.add(1, '');

        return String.join(parts, '\n');
    }

    private static String buildPrompt(Opportunity opp, String activityData) {
        String oppContext = 'OPPORTUNITY: ' + opp.Name + '\n'
            + 'Account: ' + (opp.Account?.Name != null ? opp.Account.Name : 'Unknown') + '\n'
            + 'Stage: ' + opp.StageName + '\n'
            + 'Amount: ' + (opp.Amount != null ? '$' + opp.Amount.setScale(0).toPlainString() : 'N/A') + '\n'
            + 'Close Date: ' + (opp.CloseDate != null ? opp.CloseDate.format() : 'N/A') + '\n'
            + 'Created: ' + (opp.CreatedDate != null ? opp.CreatedDate.format('yyyy-MM-dd') : 'N/A') + '\n'
            + 'Owner: ' + (opp.Owner?.Name != null ? opp.Owner.Name : 'Unknown') + '\n'
            + 'Next Step: ' + (opp.NextStep != null ? opp.NextStep : '') + '\n'
            + 'Description: ' + (opp.Description != null ? opp.Description : '') + '\n';

        return 'You are an expert sales analyst at Pawsible, a B2B pet food and supply company. '
            + 'You are creating a Deal Room Briefing — a structured intelligence report that helps reps '
            + 'understand how this deal was won so they can replicate the playbook on similar opportunities.\n\n'
            + 'CONTEXT:\n'
            + oppContext + '\n'
            + 'COMPLETE DEAL ACTIVITY HISTORY:\n'
            + activityData + '\n\n'
            + 'TASK: Analyze ALL the activity above and produce a structured Deal Room Briefing. '
            + 'Return STRICT JSON matching this exact schema (no markdown, no commentary):\n'
            + '{\n'
            + '  "dealStats": {\n'
            + '    "totalTouchpoints": 0,\n'
            + '    "primaryChannel": "Email|Meeting|Phone|Mixed"\n'
            + '  },\n'
            + '  "keyContacts": [\n'
            + '    {"name": "", "title": "", "role": "Decision Maker|Evaluator|Champion|Influencer|Blocker", "sentiment": "Positive|Neutral|Cautious|Resistant"}\n'
            + '  ],\n'
            + '  "timeline": [\n'
            + '    {"entryDate": "Jan 15", "entryType": "meeting|email|task|call|milestone", "title": "Short title", "summary": "1-2 sentences", "isMilestone": false}\n'
            + '  ],\n'
            + '  "narrative": "2-3 paragraphs telling the complete deal story — how it started, key turning points, what sealed the deal. Write in past tense, concise but vivid.",\n'
            + '  "objections": [\n'
            + '    {"objection": "The buyer concern", "resolution": "How it was resolved", "raisedBy": "Contact name"}\n'
            + '  ],\n'
            + '  "commercialTerms": [\n'
            + '    {"term": "Term name (e.g. Initial Order, Payment Terms, SKU Count)", "detail": "The agreed value"}\n'
            + '  ],\n'
            + '  "playbook": [\n'
            + '    {"recommendation": "What to do on similar deals", "rationale": "Why this worked here"}\n'
            + '  ]\n'
            + '}\n\n'
            + 'RULES:\n'
            + '- timeline: Include 5-10 key moments, chronologically. Mark true turning points as isMilestone=true.\n'
            + '- entryDate: Use short format like "Jan 15", "Feb 3" — derive from the activity dates.\n'
            + '- narrative: Tell the STORY. Not a list of events. A narrative a rep can read in 60 seconds.\n'
            + '- objections: Infer from email content and meeting notes. If none apparent, return empty array.\n'
            + '- commercialTerms: Infer from opportunity amount, deal name, and any terms mentioned in emails/notes. Always include at least "Deal Value" and "Stage".\n'
            + '- playbook: 3-5 actionable recommendations based on what worked in this deal. Be specific to Pawsible (B2B pet food/supply distribution).\n'
            + '- keyContacts: Use the OpportunityContactRoles provided. Infer sentiment from email tone and engagement patterns.\n'
            + '- primaryChannel: Determine from the ratio of meetings vs emails vs tasks.\n'
            + '- Return valid JSON only. No markdown. No explanation. No code fences.';
    }

    private static String callModelsAPI(String promptText) {
        aiplatform.ModelsAPI.createGenerations_Request request =
            new aiplatform.ModelsAPI.createGenerations_Request();
        request.modelName = 'sfdc_ai__DefaultVertexAIGeminiPro25';

        aiplatform.ModelsAPI_GenerationRequest requestBody =
            new aiplatform.ModelsAPI_GenerationRequest();
        request.body = requestBody;
        requestBody.prompt = promptText;

        aiplatform.ModelsAPI modelsAPI = new aiplatform.ModelsAPI();
        aiplatform.ModelsAPI.createGenerations_Response response =
            modelsAPI.createGenerations(request);

        if (response.Code200 != null && response.Code200.generation != null) {
            return response.Code200.generation.generatedText;
        }
        return null;
    }

    private static String cleanOutput(String output) {
        if (output == null) return '';
        String t = output.trim();
        if (t.startsWith('```json')) t = t.substring(7);
        if (t.startsWith('```')) t = t.substring(3);
        if (t.endsWith('```')) t = t.substring(0, t.length() - 3);
        return t.trim();
    }
}
