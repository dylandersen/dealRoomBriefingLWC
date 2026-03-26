public with sharing class DealRoomBriefingResult {

    @AuraEnabled public DealStats dealStats;
    @AuraEnabled public List<KeyContact> keyContacts;
    @AuraEnabled public List<TimelineEntry> timeline;
    @AuraEnabled public String narrative;
    @AuraEnabled public List<Objection> objections;
    @AuraEnabled public List<CommercialTerm> commercialTerms;
    @AuraEnabled public List<PlaybookItem> playbook;
    @AuraEnabled public String generatedDate;

    public class DealStats {
        @AuraEnabled public Integer daysToClose;
        @AuraEnabled public Integer totalTouchpoints;
        @AuraEnabled public String primaryChannel;
        @AuraEnabled public Decimal dealValue;
        @AuraEnabled public String closeDate;
        @AuraEnabled public String stageName;
        @AuraEnabled public String accountName;
    }

    public class KeyContact {
        @AuraEnabled public String name;
        @AuraEnabled public String title;
        @AuraEnabled public String role;
        @AuraEnabled public String sentiment;
    }

    public class TimelineEntry {
        @AuraEnabled public String entryDate;
        @AuraEnabled public String entryType;
        @AuraEnabled public String title;
        @AuraEnabled public String summary;
        @AuraEnabled public Boolean isMilestone;
    }

    public class Objection {
        @AuraEnabled public String objection;
        @AuraEnabled public String resolution;
        @AuraEnabled public String raisedBy;
    }

    public class CommercialTerm {
        @AuraEnabled public String term;
        @AuraEnabled public String detail;
    }

    public class PlaybookItem {
        @AuraEnabled public String recommendation;
        @AuraEnabled public String rationale;
    }

    public static DealRoomBriefingResult parse(String jsonText) {
        if (String.isBlank(jsonText)) {
            return fallback();
        }
        try {
            return (DealRoomBriefingResult) JSON.deserialize(jsonText, DealRoomBriefingResult.class);
        } catch (Exception e) {
            System.debug('DealRoomBriefingResult.parse error: ' + e.getMessage());
            return fallback();
        }
    }

    public static DealRoomBriefingResult fallback() {
        DealRoomBriefingResult r = new DealRoomBriefingResult();
        r.dealStats = new DealStats();
        r.keyContacts = new List<KeyContact>();
        r.timeline = new List<TimelineEntry>();
        r.narrative = 'Deal briefing is temporarily unavailable.';
        r.objections = new List<Objection>();
        r.commercialTerms = new List<CommercialTerm>();
        r.playbook = new List<PlaybookItem>();
        r.generatedDate = '';
        return r;
    }
}
