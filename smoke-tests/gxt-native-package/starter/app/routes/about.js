import Route from '@ember/routing/route';
import { service } from '@ember/service';

export default class AboutRoute extends Route {
  @service clicks;

  model() {
    return { clicks: this.clicks.total };
  }
}
