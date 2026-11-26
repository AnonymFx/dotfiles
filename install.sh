#!/usr/bin/env zsh
set -eo pipefail

# Single source of truth for available targets.
valid_targets=(claude git ideavim ranger scripts vim zsh)

function print_help_msg() {
	cat <<-EOF
	Usage: install.sh TARGET
	TARGET := { all,
				claude
				git
				ideavim
				ranger
				scripts
				vim
				zsh
			}
EOF
}


function link_config() {
	local TARGET="$1"

	echo "Linking config files for $TARGET"

	case "$TARGET" in
		claude )
			mkdir -p $HOME/.claude
			ln -snf $PWD/claude/CLAUDE.md $HOME/.claude/CLAUDE.md
			ln -snf $PWD/claude/statusline.sh $HOME/.claude/statusline.sh
			# Link each skill individually, because ~/.claude/skills also holds skills not managed here.
			mkdir -p $HOME/.claude/skills
			for skilldir in "$PWD"/claude/skills/*(N/); do
				skill="${skilldir##*/}"
				target="$HOME/.claude/skills/$skill"
				if [[ -d "$target" && ! -L "$target" ]]; then
					echo "Skipping skill $skill: $target is a real directory. Remove it and re-run to link the skill."
					continue
				fi
				ln -snf "$skilldir" "$target"
			done
			;;
		git )
			ln -snf $PWD/git/global_gitignore $HOME/.gitignore_global
			ln -snf $PWD/git/gitconfig $HOME/.gitconfig
			;;
		ideavim )
			ln -snf $PWD/ideavim/ideavimrc $HOME/.ideavimrc
			;;
		ranger )
			mkdir -p $HOME/.config/ranger
			ln -snf $PWD/ranger/rifle.conf $HOME/.config/ranger/rifle.conf
			;;
		vim )
			mkdir -p $HOME/.vim
			ln -snf $PWD/vim/vim/autoload $HOME/.vim/autoload
			ln -snf $PWD/vim/vimrc $HOME/.vimrc
			;;
		scripts )
			mkdir -p "$HOME/bin"
			for scriptfile in "$PWD"/scripts/bin/*; do
				basename="${scriptfile##*/}"
				script="${basename%.*}"
				ln -snf "$scriptfile" "$HOME/bin/$script"
			done
			;;
		zsh )
			mkdir -p $HOME/bin
			ln -snf $PWD/zsh/zshrc $HOME/.zshrc
			ln -snf $PWD/zsh/system-update-prompt.sh $HOME/bin/system-update-prompt
			;;
	esac
}

function install_additional() {
	local TARGET="$1"

	case "$TARGET" in
		zsh )
			# Oh-My-Zsh
			echo "Installing oh-my-zsh"
			sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
			if [ -e $HOME/.zshrc ]; then
				source $HOME/.zshrc
			fi

			# Zsh autosuggestions plugin
			if [[ -d $ZSH_CUSTOM/plugins/zsh-autosuggestions ]]; then
				echo "Updating zsh-autosuggestions"
				pushd $ZSH_CUSTOM/plugins/zsh-autosuggestions
				git pull
				popd
			else
				echo "Installing zsh-autosuggestions"
				git clone git@github.com:zsh-users/zsh-autosuggestions.git $ZSH_CUSTOM/plugins/zsh-autosuggestions
			fi
			# Zsh syntax highlighting
			if [[ -d $ZSH_CUSTOM/plugins/zsh-syntax-highlighting ]]; then
				echo "Updating zsh-syntax-highlighting"
				pushd $ZSH_CUSTOM/plugins/zsh-syntax-highlighting
				git pull
				popd
			else
				echo "Installing zsh-syntax-highlighting"
				git clone git@github.com:zsh-users/zsh-syntax-highlighting.git $ZSH_CUSTOM/plugins/zsh-syntax-highlighting
			fi
			# spaceship theme
			echo "Installing/Updating spaceship theme"
			SPACESHIP_TARGET="$ZSH_CUSTOM/themes/spaceship-prompt"
			if [ ! -e "$SPACESHIP_TARGET" ]; then
				git clone git@github.com:denysdovhan/spaceship-prompt.git "$SPACESHIP_TARGET"
				ln -sf "$ZSH_CUSTOM/themes/spaceship-prompt/spaceship.zsh-theme" "$ZSH_CUSTOM/themes/spaceship.zsh-theme"
			else
				pushd "$SPACESHIP_TARGET"
				git pull
				popd
			fi
			;;

		vim )
			# Install powerline fonts
			# clone
			git clone https://github.com/powerline/fonts.git --depth=1
			# install
			cd fonts
			./install.sh
			# clean-up a bit
			cd ..
			rm -rf fonts
			;;
	esac
}

function install() {
	local TARGET="$1"
	echo -e "Do you want to install \033[1;33m$TARGET\033[0m [(Y)es/(n)o]:"
	read line
	if [[ "$line" == Y* ]] || [[ "$line" == y* ]] || [ -z "$line" ]; then
		install_additional $TARGET
		link_config $TARGET
	fi
}

# Check if script is called from the dotfiles folder
# If not, link creation will not work
if [[ $0 != "./install.sh" ]]; then
	echo "Please execute the install script in the dotfiles folder"
	exit 1
fi

echo "Starting installation..."
if [[ $# -eq 0 ]]; then
	print_help_msg
	exit 0
elif [[ $# -gt 1 ]]; then
	echo "You can only specify one target"
	exit 1
elif [[ $1 == all ]]; then
	for target in $valid_targets; do
		install $target
	done
elif (( ${valid_targets[(Ie)$1]} )); then
	install $1
else
	echo "$1 is not a valid target"
	print_help_msg
	exit 1
fi
