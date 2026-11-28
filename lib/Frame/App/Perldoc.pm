use Object::Pad ':experimental(:all)';

package Frame::App::Perldoc;

our $VERSION = '0.01_02';

class Frame::App::Perldoc : isa(Frame) : does(Frame::Base) :
  does(Frame::App::Perldoc::plenv) : does(Frame::Config);

use utf8;
use v5.44;

use Const::Fast;
use Path::Tiny;
use IO::Handle::Common;
use Text::Xslate;
use List::Util qw'uniq any all';
use Syntax::Keyword::Dynamically;
use Getopt::Long
  qw(GetOptionsFromArray :config no_ignore_case pass_through autoabbrev);

use Frame::App::Perldoc::Perl;

const our $xs => Text::Xslate->new( path => './view' );

field $req;
field $uribase;

field $perllist_ord : reader   = [];
field $perllist     : accessor = {};
field $perl { $self->perl( $$perllist_ord[0] ) };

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
    $self->load_installed_perl;

    # $self->load_cache if path("$cachedir/modlist.json");
    dmsg $self->config;
};

method cli ($argv) {
    my %clidest = ();
    GetOptionsFromArray( $argv, $self->config, 'config=s@' );
}

method perl ( $ver //= $$perllist_ord[0] ) {
    dynamically $perl = $$perllist{$ver};
    $perl;
}

method render( $template, $data, %opt ) {
    $xs->render(
        $template,
        {
            uribase  => $uribase,
            currperl =>
              { $self->stash->{perl}->version => $self->stash->{perl} },
            perllist => $ca->stash->{perllist},
            %$data
        }
    );
}

method load_installed_perl {
    push @$perllist_ord, reverse $self->plenv->versions;

    %$perllist = map {
        my ( $verstr, $text ) = ( $_ =~ /^[\s*]+([^\s]+)(\s.+)?$/g );
        $_ = $verstr;

        # dynamically $ENV{PLENV_VERSION} = $verstr;
        my $perl =
          Frame::App::Perldoc::Perl->new( version => $verstr, app => $self );

        ( $verstr => $perl )
    } @$perllist_ord;
}

method req {
    $req || fatal "Transaction life cycle not yet started.";
}

method modlist_page ($tx) {
    my $res = $tx->req->new_response(200);

    my $content = $self->render(
        'modlist.tx',
        {
            title => (
                join ' ', ( 'Perl', $tx->stash->{perl}->version, 'Module List' )
            ),
            modlist => [ $self->perl->modlist->v ]
        }
    );

    $res->body($content);
    $res;
}

method perldoc_page( $c, $name //= 'perl' ) {
    my $req = $c->req;
    my $res = $req->new_response(200);

    my ($module) = $self->perl->pod($name);
    return $c->render_404 unless $module;
    dmsg $module;
    my $html = $module->pod_html( charset => $self->charset );

    # This isn't working when outside of render...
    # Text::Xslate::mark_raw( $$html{content} );

    $res->status(200);
    $res->content_type( 'text/html; charset=' . $self->charset . ';' );

    my $body = $self->render(
        'module.tx',
        {
            $module->info->%*,
            $module->meta->%*,
            html => {
                content => Text::Xslate::mark_raw( $$html{content} ),
                toc     => Text::Xslate::mark_raw( $$html{toc} )
            }
        }
    );

    $res->body($body);
    $res;
}

method perl_index($tx) {
    $self->perldoc_page( $tx, 'perl' );
}

method startup {
    my $r   = $self->routes;
    my $app = $self->app;

    my %perlver_route = ();

    my $defaultver = $r->under(
        '/',
        sub($c) {
            $c->stash->{perl}     = $self->perl;
            $c->stash->{perllist} = $perllist->%{@$perllist_ord};
            return $app->perl_index($self) if $c->req->path_info eq '/';
            1;
        }
    );

    foreach my ( $ver, $info ) ( $perllist->%{@$perllist_ord} ) {
        $perlver_route{$ver} = $r->under(
            "/$ver",
            sub ( $c, $ver, @arg ) {
                $c->stash->{perl} = $self->perl($ver);
                $c->stash->{perllist} //= $perllist->%{@$perllist_ord};
                return $app->perl_index($self) if $c->req->path_info eq "/$ver";
                1;
            }
        );
    }

    dmsg $defaultver->get(
        '/pod/:name',
        sub ( $c, $name, @arg ) {
            my $res = $self->perldoc_page( $c, $name );
            $res || $self->render_404;
        }
    );

    # $pod->get(
    #     '/:name' => sub ( $self, $name //= 'perl' ) {

    #     }
    # );

    # $defaultver->get(
    #     '/' => sub ($c) {
    #         my $res = $app->perl_index($c);
    #     }
    # );

    $defaultver->get(
        '/modlist' => sub ($c) {
            $app->modlist_page($c);
        }
    );

    # my $static = $r->under(
    #     '/s',
    #     sub {
    #         # dmsg \@_;
    #         1;
    #     }
    # );

    # $static->get(
    #     '/:path',
    #     sub ( $c, $path ) {
    #         my $res = $c->req->new_response(200);
    #         $res->body( path("./share/static/$path")->openr_raw );

    #         # dmsg( $self, $c, $path, $res );
    #         $res;
    #     }
    # );

    $r->get(
        '/favicon.ico',
        sub ($c) {
            my $res = $c->req->new_response(200);
            $res->body( path('./share/static/favicon.ico')->openr_raw );

            # dmsg( $self, $c, $res );
            $res;
        }
    );

    # $r->get(
    #     '/s/bulma.min.css',
    #     sub ($c) {
    #         my $res = $c->req->new_response(200);
    #         $res->body( path('./inc/bulma/css/bulma.min.css')->openr_raw );
    #         $res;
    #     }
    # );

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
