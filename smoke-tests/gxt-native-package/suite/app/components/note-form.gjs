import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { service } from '@ember/service';
import { on } from '@ember/modifier';

export default class NoteForm extends Component {
  @service notes;
  @tracked draft = '';

  update = (event) => {
    this.draft = event.target.value;
  };

  save = () => {
    this.notes.add(this.draft);
    this.draft = '';
  };

  <template>
    <input data-test-draft value={{this.draft}} {{on 'input' this.update}} />
    <p data-test-preview>{{this.draft}}</p>
    <button type='button' data-test-save {{on 'click' this.save}}>Save</button>
  </template>
}
