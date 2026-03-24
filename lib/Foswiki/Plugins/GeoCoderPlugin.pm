# Plugin for Foswiki - The Free and Open Source Wiki, https://foswiki.org/
#
# GeoCoderPlugin is Copyright (C) 2024-2026 Michael Daum http://michaeldaumconsulting.com
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License
# as published by the Free Software Foundation; either version 2
# of the License, or (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
# GNU General Public License for more details, published at
# http://www.gnu.org/copyleft/gpl.html

package Foswiki::Plugins::GeoCoderPlugin;

=begin TML

---+ package Foswiki::Plugins::GeoCoderPlugin

plugin class to hook into the foswiki core

=cut

use strict;
use warnings;

use Foswiki::Func ();
use Foswiki::Contrib::JsonRpcContrib ();

our $VERSION = '1.00';
our $RELEASE = '%$RELEASE%';
our $SHORTDESCRIPTION = 'Get geo location of addresses';
our $LICENSECODE = '%$LICENSECODE%';
our $NO_PREFS_IN_TOPIC = 1;
our $core;

=begin TML

---++ initPlugin($topic, $web, $user) -> $boolean

initialize the plugin, automatically called during the core initialization process

=cut

sub initPlugin {

  Foswiki::Func::registerTagHandler('GEOCODE', sub { 
    return getCore()->GEOCODE(@_); 
  });

  Foswiki::Contrib::JsonRpcContrib::registerMethod("GeoCoderPlugin", "geoCode", sub {
    return getCore()->jsonRpcGeoCode(@_);
  });

  return 1;
}

=begin TML

---++ finishPlugin

finish the plugin and the core if it has been used,
automatically called during the core initialization process

=cut

sub finishPlugin {
  $core->finish() if $core;
  undef $core;
}

=begin TML

---++ getCore() -> $core

returns a singleton core object for this plugin

=cut

sub getCore {
  unless (defined $core) {
    require Foswiki::Plugins::GeoCoderPlugin::Core;
    $core = Foswiki::Plugins::GeoCoderPlugin::Core->new();
  }
  return $core;
}

1;
