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

package Foswiki::Plugins::GeoCoderPlugin::Core;

=begin TML

---+ package Foswiki::Plugins::GeoCoderPlugin::Core

core class for this plugin

an singleton instance is allocated on demand

=cut

use strict;
use warnings;

use Foswiki::Func ();
use Foswiki::Contrib::CacheContrib ();
use Error qw(:try);
use Geo::Coder::OSM ();
use Data::Dump qw(dump);

use constant TRACE => 0; # toggle me

=begin TML

---++ ClassMethod new() -> $core

constructor for a Core object

=cut

sub new {
  my $class = shift;

  my $this = bless({
    source => $Foswiki::cfg{GeoCoderPlugin}{Source} // "https://nominatim.openstreetmap.org",
    @_
  }, $class);

  return $this;
}

=begin TML

---++ ObjectMethod finish()

makes sure all sub-objects are deconstructed as well

=cut

sub finish {
  my $this = shift;

  undef $this->{_geoCoder};
}

=begin TML

---++ ObjectMethod GEOCODE($params, $topic, $web) -> $string

implements the %GEOCODE macro

=cut

sub GEOCODE {
  my ($this, $session, $params, $topic, $web) = @_;

  _writeDebug("called GEOCODE()");
  my $text = $params->{_DEFAULT};
  my $lon = $params->{lon};
  my $lat = $params->{lat};
  
  my @locations;

  if ($text) {
    @locations = $this->geoCoder->geocode(
      location => $text,
    );
  } elsif (defined($lon) && defined($lat)) {
    my $location = $this->geoCoder->reverse_geocode(
      lat => $lat,
      lon => $lon,
    );
    push @locations, $location if $location;
  } else {
    return _inlineError("no address specified") 
  }

  return "" unless @locations;
 
  if (Foswiki::Func::isTrue($params->{raw}, 0)) {
    return '<pre>'.dump(\@locations).'</pre>';
  }
  
  my $format = $params->{format} // '$display_name';
  my $limit = $params->{limit} // 0;
  my $skip = $params->{skip} // 0;
  my $addressType = $params->{addresstype};
  my $include = $params->{include};
  my $exclude = $params->{exclude};

  _writeDebug("format=$format");

  my @result = ();
  my $index = 0;
  foreach my $location (@locations) {
    $index++;
    next if $skip && $index <= $skip;
    last if $limit && $index > $limit;

    next if $addressType && $location->{addresstype} && $location->{addresstype} ne $addressType;
    next if $include && $location->{display_name} && $location->{display_name} !~ /$include/;
    next if $exclude && $location->{display_name} && $location->{display_name} =~ /$exclude/;

    my $line = $format;

    foreach my $key (keys %$location) {
      my $val = $location->{$key};
      #_writeDebug("$key=$val");

      if (ref($val) eq 'ARRAY') {
        $val = join(", ", @$val);
        $line =~ s/\$$key\b/$val/g;
        next;
      } 

      if (ref($val) eq 'HASH') {
        foreach my $subKey (keys %$val) {
          my $subVal = $val->{$subKey};
          $line =~ s/\$$key.$subKey\b/$subVal/g;
        }
        next;
      } 

      $line =~ s/\$$key\b/$val/g;
    }
    push @result, $line;
  }

  my $header = $params->{header} // "";
  my $footer = $params->{footer} // "";
  my $separator = $params->{separator} // "";

  my $result = $header.join($separator, @result).$footer;
  $result = Foswiki::Func::decodeFormatTokens($result);

  _writeDebug("result=$result");

  return $result;
}

=begin TML

---++ ObjectMethod jsonRpcGeoCode($session, $request)

JSON-RPC implementation of the =geoCode= endpoint

=cut

sub jsonRpcGeoCode {
  my ($this, $session, $request) = @_;

  throw Error::Simple("access denied") unless Foswiki::Func::getContext()->{authenticated};

  my $text = $request->param("query");
  my $lon = $request->param("lon");
  my $lat = $request->param("lat");

  my @locations;

  if ($text) {
    @locations = $this->geoCoder->geocode(
      location => $text,
    );
  } elsif (defined($lon) && defined($lat)) {
    my $location = $this->geoCoder->reverse_geocode(
      lat => $lat,
      lon => $lon,
    );
    push @locations, $location if $location;
  } else {
    throw Error::Simple("no address specified");
  }

  my $limit = $request->param("limit") // 0;
  my $skip = $request->param("skip") // 0;
  my $addressType = $request->param("addresstype");
  my $include = $request->param("include");
  my $exclude = $request->param("exclude");

  my @result = ();
  my $index = 0;
  foreach my $location (@locations) {
    $index++;
    next if $skip && $index <= $skip;
    last if $limit && $index > $limit;

    next if $addressType && $location->{addresstype} && $location->{addresstype} ne $addressType;
    next if $include && $location->{display_name} && $location->{display_name} !~ /$include/;
    next if $exclude && $location->{display_name} && $location->{display_name} =~ /$exclude/;

    push @result, $location;
  }

  return \@result;
}

=begin TML

---++ ObjectMethod geoCoder() -> $coder

returns a Geo::Coder::OSM object

=cut

sub geoCoder {
  my $this = shift;

  unless ($this->{_geoCoder}) {
    my $ua = Foswiki::Contrib::CacheContrib::getUserAgent("GeoCoderPlugin");

    # must be set to obey policy
    $ua->default_header("Referer" => $Foswiki::cfg{DefaultUrlHost});

    $Geo::Coder::OSM::SOURCES{osm} = $this->{source};

    $this->{_geoCoder} = Geo::Coder::OSM->new(
      ua => $ua,
      debug => TRACE
    );
  }

  return $this->{_geoCoder};
}

## static helpers

sub _writeDebug {
  return unless TRACE;
  #Foswiki::Func::writeDebug("GeoCoderPlugin::Core - $_[0]");
  print STDERR "GeoCoderPlugin::Core - $_[0]\n";
}

sub _inlineError {
  return "<span class='foswikiAlert'>$_[0]</span>";
}

1;
