import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import PowerSelect from 'ember-power-select/components/power-select';

export class CitySelect extends Component {
  cities = ['Barcelona', 'Berlin', 'Lisbon', 'Madrid'];
  @tracked city = 'Lisbon';

  choose = (city) => {
    this.city = city;
  };

  <template>
    <section data-test-power-select>
      <PowerSelect
        @options={{this.cities}}
        @selected={{this.city}}
        @onChange={{this.choose}}
        @searchEnabled={{true}}
        as |city|
      >
        {{city}}
      </PowerSelect>
      <p data-test-city>{{this.city}}</p>
    </section>
  </template>
}

<template><CitySelect /></template>
