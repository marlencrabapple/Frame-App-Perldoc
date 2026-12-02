use Object::Pad ':experimental(:all)';

package Frame::App::Perldoc;

our $VERSION = '0.01_02';

class Frame::App::Perldoc : isa(Frame) : does(Frame::App::Perldoc::plenv) :
  does(Frame::Config);

use utf8;
use v5.44;

use Const::Fast;
use Path::Tiny;
use IO::Handle::Common;
use List::Util qw'uniq any all first';
use Syntax::Keyword::Dynamically;
use Getopt::Long
  qw(GetOptionsFromArray :config no_ignore_case pass_through autoabbrev);

use Frame::App::Perldoc::Perl;

# const our $xs => Text::Xslate->new( path => './view' );

# field $req;
field $uribase;

field $perllist_ord : reader   = [];
field $perllist : accessor = [];

field $cachedir;

ADJUST : params (%param) {

    # dmsg \%param, $param{argv};
    $self->cli( $param{argv} );

    #     $cachedir = path(
    #             $param{cachedir} // $ENV{CACHEDIR} // '._'
    #           . ( __PACKAGE__ =~ s/::/-/rg )
    #           . '-cache-'
    #           . Frame::Base::epoch()
    #     );

    #     $cachedir->mkdir unless $cachedir->is_dir;

    # $self->load_cache if path("$cachedir/modlist.json");
    dmsg $self->config;
};

method cli ($argv) {
    my %clidest = ();
    GetOptionsFromArray( $argv, $self->config, 'config=s@' );
}

method perl ( $ver //= $$perllist[0]->version ) {
    first { $_->version eq $ver } @$perllist    #$$perllist{$ver};
}

method load_installed_perl {
    $perllist //= [];
    my $system;
    foreach my ( $i, $plenv_ver ) #$ver, $text )
      ( 
        builtin::indexed sort { join ' ', @$a cmp join ' ', @$b[0] }
        map  { [ ( $_ =~ /^[\s*]+([^\s]+)(\s.+)?$/g ) ] }
          $self->plenv->versions )
    {
        # if($ver eq 'system') {$system = $ver; next}
        push @$perllist,
          Frame::App::Perldoc::Perl->new(
            version            => $$plenv_ver[0],
            app                => $self,
            plenv_version_text => $$plenv_ver[1],
            ( $i > 0 ? ( uri_version => 1 ) : () )
          );

        #   dmsg $i, $$perllist[scalar @$perllist -1]->uri_version;
        push @$perllist_ord, $$plenv_ver[0];
    }

    # push @$perllist_ord, 'system' if $self->config->{enable_system_perl};
    return $perllist;
}

method startup {
    my $r   = $self->routes;
    my $app = $self->app;

    $self->load_installed_perl;

    my %perlver_route = ();

    my $defaultver = $r->under(
        '/',
        sub($c) {
            $c->stash->{perl}     = $self->perl;
            $c->stash->{perllist}     = $perllist;
            $c->stash->{default_perl} = $$perllist[0];
            return $c->perl_index_page if $c->req->path_info eq '/';
            1;
        }
    );

    $defaultver->get(
        '/modlist',
        sub { 1 },
        \&Frame::App::Perldoc::Controller::modlist_page
    );

    $defaultver->get(
        '/pod/:name' => {
            name => sub ( $self, $req, $name ) {
                any { $_->name eq $name ? 1 : 0 } $self->perl->modlist->v;
            }
        } => \&Frame::App::Perldoc::Controller::module_page
    );

    foreach my ($ver) (@$perllist) {

        # dmsg $ver, $ver->version;
        $perlver_route{ $ver->version } = $r->under(
            '/' . $ver->version,
            sub ( $c, @arg ) {
                $c->stash->{perl}         = $self->perl( $ver->version );
                $c->stash->{perllist}     = $perllist;
                $c->stash->{default_perl} = $$perllist[0];
                return $c->perl_index_page
                  if $c->req->path_info eq '/' . $ver->version;
                1;
            }
        );


        $perlver_route{ $ver->version }->get(
            '/pod/:name' => {
                name => sub ( $self,$req,$name ) {
                    any { $_->name eq $name ? 1 : 0 }
                      $self->perl($ver->version)->modlist->v;
                }
            } => \&Frame::App::Perldoc::Controller::module_page
        );
        $perlver_route{ $ver->version }->get( '/modlist' => sub { 1 } => \&Frame::App::Perldoc::Controller::modlist_page 
        );
    }

    $r->get(
        '/favicon.ico',
        sub ($c) {
            my $res = $c->req->new_response(200);
            $res->body( path('./share/static/favicon.ico')->openr_raw );
            $res;
        }
    );

    $r->get(
        '/s/:path',
        sub ( $c, $path ) {
            my $res = $c->req->new_response(200);

            $res->body(
                (
                    path(
                        $path eq 'bulma.min.css'
                        ? './inc/bulma/css/bulma.min.css'
                        : "./share/static/$path"
                    )->openr_raw
                )
            );

            $res;
        }
    );

    # dmsg $r;    # \%perlver_route, $defaultver;

    $self;
}

=encoding utf-8

=head1 NAME

Frame::App::Perldoc - Blah blah blah

=head1 SYNOPSIS

  use Frame::App::Perldoc;

=head1 DESCRIPTION

Frame::App::Perldoc is

=head1 AUTHOR

Ian P Bradley E<lt>ian@pennyfoss.orgE<gt>

=head1 COPYRIGHT

Copyright 2026- Ian P Bradley

=head1 LICENSE

This library is free software; you can redistribute it and/or modify
it under the same terms as Perl itself.

=head1 SEE ALSO

=cut
