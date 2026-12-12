import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import Service, { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";

export default class SelfAnonymization extends Service {
  @service currentUser;
  @service messageBus;

  @tracked deadline;
  @tracked seconds;
  @tracked busy = false;
  @tracked failed = false;
  @tracked canceled = false;
  revision = 0;
  endTime = 0;

  constructor() {
    super(...arguments);
    const pending = this.currentUser?.self_anonymization_pending;
    if (pending) {
      this.scheduled(pending);
    }
  }

  get remaining() {
    const s = this.seconds;
    return [Math.floor(s / 3600), Math.floor(s / 60) % 60, s % 60]
      .map((part) => String(part).padStart(2, "0"))
      .join(":");
  }

  get localDeadline() {
    return new Date(this.deadline * 1000).toLocaleString();
  }

  watch() {
    const channel = "/self-anonymization/" + this.currentUser.id;
    const reload = () => this.refresh();
    this.messageBus.subscribe(channel, reload);
    window.addEventListener("focus", reload);
    return () => {
      this.messageBus.unsubscribe(channel, reload);
      window.removeEventListener("focus", reload);
    };
  }

  @action
  scheduled({ deadline, now }) {
    this.revision++;
    this.failed = false;
    if (deadline) {
      this.canceled = false;
    }
    this.deadline = deadline;
    this.endTime = Date.now() + (deadline - now) * 1000;
    this.tick();
  }

  tick() {
    this.seconds = Math.max(0, Math.ceil((this.endTime - Date.now()) / 1000));
  }

  async refresh() {
    const revision = ++this.revision;
    try {
      const result = await ajax("/self-anonymize.json");
      if (revision === this.revision) {
        this.scheduled(result);
      }
    } catch {
      if (revision === this.revision) {
        this.failed = true;
      }
    }
  }

  @action
  async cancelRequest() {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.revision++;
    try {
      this.scheduled(await ajax("/self-anonymize.json", { type: "DELETE" }));
      this.canceled = true;
    } catch {
      this.failed = true;
    } finally {
      this.busy = false;
    }
  }
}
