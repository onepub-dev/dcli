#! /usr/bin/env dcli

import 'dart:convert';

import 'package:dcli/dcli.dart' show echo;

void main(List<String> args) {
  echo(jsonEncode(args), newline: true);
}
