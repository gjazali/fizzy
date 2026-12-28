# Fizzy

> [!NOTE]
> This is a fork of Fizzy that I maintain for a number of fixes and improvements on top of the upstream version:
>
> - [upstream-pr/fix/board-refresh](https://github.com/gjazali/fizzy/tree/upstream-pr/fix/board-refresh): Fixed an issue in long columns where if you open a card and then delete it or move it to another board, the card can still show up on the board when you go back.
> - [upstream-pr/fix/board-navigation](https://github.com/gjazali/fizzy/tree/upstream-pr/fix/board-navigation): Fixed an issue where opening a card from a filtered view (e.g., cards assigned to me under All Boards), changing the card to another column, and then going back causes a return to the card's own board instead of back to the filtered view.
> - [upstream-pr/feat/cable-and-jobs-sidecar](https://github.com/gjazali/fizzy/tree/upstream-pr/feat/cable-and-jobs-sidecar): Highly improved idle resource consumption by moving the Action Cable and Active Job from database polling to Valkey and Sidekiq. Before this, Solid Cable and Solid Queue relied on high-frequency database polling at an interval of 0.1 seconds each.
> - [upstream-pr/feat/sso-support](https://github.com/gjazali/fizzy/tree/upstream-pr/feat/sso-support): Adds support for OpenID Connect (OIDC) single sign-on, including support for access management based on groups.
>
> I intend to regularly pull changes from upstream to keep this fork updated.

This is the source code of [Fizzy](https://fizzy.do/), the Kanban tracking tool for issues and ideas by [37signals](https://37signals.com).

## Running your own Fizzy instance

The easiest way to self-host Fizzy is with [ONCE](https://github.com/basecamp/once).
It will guide you through the initial setup, and keep your instance up to date automatically. It has everything you need for a fully-functional, single-machine deployment.

To get started, run this on the machine where you want to install Fizzy:

```sh
curl https://get.once.com/fizzy | sh
```

### Deploying with Docker

If you'd rather run our pre-built Docker image yourself, you can find the details in our [Docker deployment guide](docs/docker-deployment.md).

### Deploying with Kamal

If you want more flexibility to customize your Fizzy installation by changing its code, and deploy those changes to your server, then we recommend you deploy Fizzy with Kamal. You can find a complete walkthrough of doing that in our [Kamal deployment guide](docs/kamal-deployment.md).


## Development

You are welcome -- and encouraged -- to modify Fizzy to your liking.
Please see our [Development guide](docs/development.md) for how to get Fizzy set up for local development.


## Contributing

We welcome contributions! Please read our [style guide](STYLE.md) before submitting code.


## License

Fizzy is released under the [O'Saasy License](LICENSE.md).
