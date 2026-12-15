# The rank of a player, always printed in square brackets after the name:
# `Zev [Novice]`. A rank is won, never bought: a finished hunt on SENIOR makes a
# Senior, a finished hunt on EXPERT makes an Expert, and only a duel won against
# an Expert or a Master makes a Master.
module SnakeNestRanks
  RANKS = [:novice, :senior, :expert, :master].freeze
  RANK_NAMES = { novice: 'Novice', senior: 'Senior', expert: 'Expert', master: 'Master' }.freeze
  # The difficulty whose finished hunt lifts the player into the rank above it.
  HUNT_RANKS = { senior: :senior, expert: :expert }.freeze
  # A duel only makes a Master when the opponent already stands that high.
  DUEL_MASTER_FOES = [:expert, :master].freeze

  def player_rank
    SnakeNestRanks::RANKS.include?(@rank) ? @rank : :novice
  end

  def rank_number(rank)
    SnakeNestRanks::RANKS.index(rank) || 0
  end

  # The name of a rank as the screen prints it, in the language of the game.
  def rank_name(rank = player_rank)
    translate(SnakeNestRanks::RANK_NAMES[rank] || SnakeNestRanks::RANK_NAMES[:novice])
  end

  # A rank may arrive as a symbol or as the text the server sends along a duel.
  def rank_from_value(value)
    rank = value.is_a?(String) ? value.to_sym : value
    SnakeNestRanks::RANKS.include?(rank) ? rank : nil
  end

  def rank_at_least?(rank, floor)
    rank_number(rank) >= rank_number(floor)
  end

  # `Name [Rank]` is the only way a player name is ever printed.
  def rank_tagged(name, rank)
    return name.to_s if rank.nil? || rank == false
    "#{name} [#{rank_name(rank)}]"
  end

  def player_name_text
    name = (@account_fields && @account_fields[:username]).to_s
    name.empty? ? translate('PLAYER') : name
  end

  def player_tagged_name
    rank_tagged(player_name_text, player_rank)
  end

  # Raising is one way only: a hunt or a duel never lowers a rank.
  def rank_raise(rank)
    return nil unless SnakeNestRanks::RANKS.include?(rank)
    return nil unless rank_number(rank) > rank_number(player_rank)
    @rank = rank
    @progress_dirty = true
    rank
  end

  # The rank a finished hunt of this difficulty promotes into, or nil.
  def rank_after_hunt(difficulty)
    rank_raise(SnakeNestRanks::HUNT_RANKS[difficulty])
  end

  # Beating an Expert or a Master in a duel makes a Master.
  def rank_after_duel(won, opponent_rank)
    return nil unless won
    return nil unless SnakeNestRanks::DUEL_MASTER_FOES.include?(rank_from_value(opponent_rank))
    rank_raise(:master)
  end

  # EXPERT is a locked level until the player stands at least as a Senior.
  def expert_difficulty_unlocked?
    rank_at_least?(player_rank, :senior)
  end
end
