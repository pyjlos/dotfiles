return {
  {
    "smart-splits-nvim/smart-splits.nvim",
    version = "^3.0.0",
    dependencies = {
      {
        "adriankarlen/smart-splits-backend-herdr",
        commit = "da1e50ae7bec7a7c2781aaf5a531eff350bdab20",
        main = "smart-splits-backend-herdr",
        opts = {},
      },
    },
    opts = {
      mux = { backend = "smart-splits-backend-herdr" },
    },
    -- Ctrl-hjkl alone is ambiguous with other control codes on a legacy
    -- terminal connection (confirmed live: herdr never saw the chord at all,
    -- even after enabling WezTerm's kitty keyboard protocol and a full
    -- restart). Ctrl-Alt-hjkl has no such collision, per herdr's own docs.
    keys = {
      { "<C-A-h>", function() require("smart-splits").move_cursor_left() end, desc = "Move to left split/pane" },
      { "<C-A-j>", function() require("smart-splits").move_cursor_down() end, desc = "Move to below split/pane" },
      { "<C-A-k>", function() require("smart-splits").move_cursor_up() end, desc = "Move to above split/pane" },
      { "<C-A-l>", function() require("smart-splits").move_cursor_right() end, desc = "Move to right split/pane" },
      { "<A-h>", function() require("smart-splits").resize_left() end, desc = "Resize split/pane left" },
      { "<A-j>", function() require("smart-splits").resize_down() end, desc = "Resize split/pane down" },
      { "<A-k>", function() require("smart-splits").resize_up() end, desc = "Resize split/pane up" },
      { "<A-l>", function() require("smart-splits").resize_right() end, desc = "Resize split/pane right" },
    },
  },
}
