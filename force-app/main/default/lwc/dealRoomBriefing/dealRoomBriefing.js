import { LightningElement, api, track } from "lwc";
import getBriefing from "@salesforce/apex/DealRoomBriefingController.getBriefing";
import regenerateBriefing from "@salesforce/apex/DealRoomBriefingController.regenerateBriefing";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import AGENTFORCE_ICON from "@salesforce/resourceUrl/AgentforceRGBIcon";

export default class DealRoomBriefing extends LightningElement {
  _recordId;
  _initialLoadDone = false;

  @api
  get recordId() {
    return this._recordId;
  }
  set recordId(value) {
    this._recordId = value;
    if (value && !this._initialLoadDone) {
      this._initialLoadDone = true;
      this.loadCachedData();
    }
  }

  agentforceIcon = AGENTFORCE_ICON;

  @track isLoading = false;
  @track hasError = false;
  @track errorMessage = "";
  @track data;
  @track currentLoadingMessage = "";

  loadingMessages = [
    "Reading deal activity history...",
    "Analyzing meetings and events...",
    "Parsing email conversations...",
    "Mapping contact relationships...",
    "Identifying objections and resolutions...",
    "Synthesizing deal narrative...",
    "Building your playbook...",
    "Compiling deal room briefing..."
  ];
  loadingMessageInterval = null;
  loadingMessageIndex = 0;

  CACHE_KEY_PREFIX = "dealBriefing_";
  CACHE_DURATION_MS = 20 * 60 * 1000;

  disconnectedCallback() {
    this.stopLoadingMessages();
  }

  loadCachedData() {
    try {
      const key = this.CACHE_KEY_PREFIX + this._recordId;
      const cached = sessionStorage.getItem(key);
      if (cached) {
        const parsed = JSON.parse(cached);
        if (parsed.timestamp && Date.now() - parsed.timestamp < this.CACHE_DURATION_MS) {
          this.data = this.enrichData(parsed.data);
          return;
        }
        sessionStorage.removeItem(key);
      }
    } catch (e) {
      /* sessionStorage unavailable */
    }
  }

  saveToCache(resultData) {
    try {
      const key = this.CACHE_KEY_PREFIX + this._recordId;
      sessionStorage.setItem(key, JSON.stringify({
        timestamp: Date.now(),
        data: resultData
      }));
    } catch (e) {
      /* quota exceeded or unavailable */
    }
  }

  clearCache() {
    try {
      const key = this.CACHE_KEY_PREFIX + this._recordId;
      sessionStorage.removeItem(key);
    } catch (e) {
      /* ignore */
    }
  }

  startLoadingMessages() {
    this.loadingMessageIndex = 0;
    this.currentLoadingMessage = this.loadingMessages[0];
    this.loadingMessageInterval = setInterval(() => {
      this.loadingMessageIndex =
        (this.loadingMessageIndex + 1) % this.loadingMessages.length;
      this.currentLoadingMessage = this.loadingMessages[this.loadingMessageIndex];
    }, 3000);
  }

  stopLoadingMessages() {
    if (this.loadingMessageInterval) {
      clearInterval(this.loadingMessageInterval);
      this.loadingMessageInterval = null;
    }
  }

  handleGenerate() {
    this.executeBriefing(getBriefing);
  }

  handleRegenerate() {
    this.clearCache();
    this.executeBriefing(regenerateBriefing);
  }

  executeBriefing(apexMethod) {
    this.isLoading = true;
    this.hasError = false;
    this.errorMessage = "";
    this.startLoadingMessages();

    apexMethod({ opportunityId: this.recordId })
      .then((result) => {
        if (result) {
          this.data = this.enrichData(result);
          this.saveToCache(result);
        } else {
          this.showToast("Info", "No briefing data returned.", "info");
        }
      })
      .catch((error) => {
        this.hasError = true;
        this.errorMessage =
          error?.body?.message || error?.message || "Unable to generate deal briefing.";
        this.showToast("Error", this.errorMessage, "error");
      })
      .finally(() => {
        this.isLoading = false;
        this.stopLoadingMessages();
      });
  }

  enrichData(raw) {
    const d = JSON.parse(JSON.stringify(raw));

    if (d.keyContacts) {
      d.keyContacts = d.keyContacts.map((c) => ({
        ...c,
        sentimentClass: this.contactPillClass(c.sentiment)
      }));
    }

    if (d.timeline) {
      d.timeline = d.timeline.map((entry) => ({
        ...entry,
        nodeClass: "tl-entry" + (entry.isMilestone ? " tl-milestone" : ""),
        typeClass: "tl-type tl-type-" + (entry.entryType || "task")
      }));
    }

    return d;
  }

  contactPillClass(sentiment) {
    const base = "contact-pill";
    if (!sentiment) return base;
    const s = sentiment.toLowerCase();
    if (s === "positive") return base + " contact-positive";
    if (s === "cautious" || s === "resistant") return base + " contact-cautious";
    return base;
  }

  // --- Getters ---

  get showEmptyState() {
    return !this.isLoading && !this.hasError && !this.data;
  }

  get hasData() {
    return !this.isLoading && this.data != null;
  }

  get showRegenerateButton() {
    return this.data != null;
  }

  get hasKeyContacts() {
    return this.data?.keyContacts?.length > 0;
  }

  get hasTimeline() {
    return this.data?.timeline?.length > 0;
  }

  get hasObjections() {
    return this.data?.objections?.length > 0;
  }

  get hasCommercialTerms() {
    return this.data?.commercialTerms?.length > 0;
  }

  get hasPlaybook() {
    return this.data?.playbook?.length > 0;
  }

  get formattedDealValue() {
    const val = this.data?.dealStats?.dealValue;
    if (val == null) return null;
    if (val >= 1000) {
      return "$" + (val / 1000).toFixed(val % 1000 === 0 ? 0 : 1) + "K";
    }
    return "$" + val.toLocaleString();
  }

  get indexedPlaybook() {
    if (!this.data?.playbook) return [];
    return this.data.playbook.map((item, i) => ({
      ...item,
      index: i + 1
    }));
  }

  showToast(title, message, variant) {
    this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
  }
}
