#!/bin/bash
# Objective 7: Deploy, configure, and maintain systems
# Question: Register the system with Red Hat Subscription Management (Red Hat CDN)
# This is a plain question, not a lab: a registration needs a Red Hat account,
# and the simulator runs on Rocky Linux, which cannot register to Red Hat.
# NOTE: subscription-manager 1.30 (RHEL 10) has no attach command any more:
# Simple Content Access gives the content to each registered system.

QUESTION="Your RHEL 10 system is not registered. Register it with Red Hat Subscription Management, so that it can install packages from the Red Hat Content Delivery Network (CDN). Then enable the CodeReady Linux Builder repository, and install a package from the CDN."
YOUTUBE_VIDEO="https://www.youtube.com/watch?v=Me6Y12-sux8"
ANSWER="1. Register the system with the user name of your Red Hat account:
   subscription-manager register --username=<user name>
   If you do not give --password, the command asks for the password. Then the password is not in the shell history.
   With an activation key of your organization, use: subscription-manager register --org=<organization ID> --activationkey=<key>
2. Check the registration: subscription-manager status
3. Do not attach a subscription. In RHEL 10, Simple Content Access is the default, and subscription-manager has no attach command (the documents for RHEL 8 show attach --auto).
4. List the repositories: subscription-manager repos --list-enabled (or --list for all of them). After the registration, the BaseOS and AppStream repositories are enabled.
5. Enable the repository: subscription-manager repos --enable=codeready-builder-for-rhel-10-x86_64-rpms
   To disable a repository: subscription-manager repos --disable=<repository ID>
6. Install a package from the CDN: dnf repolist, then dnf install <package>
7. To remove the registration: subscription-manager unregister. subscription-manager clean removes only the local registration data.

In the exam, the systems usually have no internet. Then you configure a remote or local repository with dnf config-manager or with a file in /etc/yum.repos.d (see the repository labs of objective 2)."
