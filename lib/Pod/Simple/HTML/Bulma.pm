use Object::Pad ':experimental(:all)';

package Pod::Simple::HTML::Bulma;

class Pod::Simple::HTML::Bulma : isa(Pod::Simple::XHTML);

use utf8;
use v5.44;

use IO::Handle::Common;

field $class : param : accessor =
  { h1 => [qw'title is-3'], h2 => [qw'title is-5'] };

# method _end_head : override {
#     dmsg $self;
#     my $h = delete $$self{in_head};

#     my $add = $self->html_h_level;
#     $add = 1 unless defined $add;
#     $h += $add - 1;

#     my $id   = $self->idify( delete $$self{htext} );
#     my $text = $$self{scratch};
#     my $head =
#         qq{<h$h id="}
#       . $self->encode_entities($id)
#       . qq{" class="}
#       . ( join ' ', map { $self->encode_entities($_) } $$class{"h$h"}->@* )
#       . qq{">$text</h$h>};
#     $$self{scratch} = $self->backlink && ( $h - $add == 0 )

#       # backlinks enabled && =head1
#       ? qq{<a href="#_podtop_">$head</a>}
#       : $head;
#     $self->emit;
#     push $$self{to_index}->@*, [ $h, $id, delete $$self{hhtml} ];
# }
