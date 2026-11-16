use Object::Pad ':experimental(:all)';

package Frame::App::Perldoc::Controller;

role Frame::App::Perldoc::Controller : does(Frame::Controller);

use v5.44;

field $perlver;
